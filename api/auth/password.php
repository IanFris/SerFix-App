<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/rate_limit.php';
require_once __DIR__ . '/../helpers/auth.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode POST.', null, 405);
}

$input = getRequestData();
$action = (string)($input['action'] ?? '');
$db = (new Database())->getConnection();

if ($action === 'request') {
    $email = trim((string)($input['email'] ?? ''));
    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        sendResponse('error', 'Tulis email lengkap, misalnya nama@email.com.', null, 400);
    }
    enforceRateLimit($db, 'otp-request-ip:' . clientIp(), 10, 3600,
        'Terlalu banyak permintaan kode. Coba lagi satu jam lagi.');
    enforceRateLimit($db, 'otp-request-email:' . strtolower($email), 3, 900,
        'Kode sudah diminta beberapa kali. Tunggu 15 menit, lalu minta lagi.');

    $stmt = $db->prepare('SELECT id, name FROM users WHERE email = :email LIMIT 1');
    $stmt->execute([':email' => $email]);
    $user = $stmt->fetch(PDO::FETCH_ASSOC);
    if ($user) {
        $otp = (string)random_int(100000, 999999);
        $otpHash = hash('sha256', $otp);
        $db->prepare('UPDATE password_reset_otps SET used_at = NOW()
                      WHERE user_id = :user_id AND used_at IS NULL')
           ->execute([':user_id' => (int)$user['id']]);
        $db->prepare('INSERT INTO password_reset_otps
                      (user_id, otp_hash, expires_at)
                      VALUES (:user_id, :otp_hash, DATE_ADD(NOW(), INTERVAL 10 MINUTE))')
           ->execute([':user_id' => (int)$user['id'], ':otp_hash' => $otpHash]);
        error_log('SerFix password reset OTP for ' . $email . ': ' . $otp);
    }

    sendResponse('success',
        'Kalau email ini terdaftar, kode 6 angkanya sudah dibuat dan berlaku 10 menit.',
        null);
}

if ($action === 'reset') {
    $email = trim((string)($input['email'] ?? ''));
    $otp = trim((string)($input['otp'] ?? ''));
    $password = (string)($input['password'] ?? '');
    if (!filter_var($email, FILTER_VALIDATE_EMAIL) ||
        !preg_match('/^\d{6}$/', $otp) ||
        strlen($password) < 6 || strlen($password) > 72) {
        sendResponse('error', 'Kodenya 6 angka, dan password baru 6 sampai 72 karakter.', null, 400);
    }
    enforceRateLimit($db, 'otp-reset-ip:' . clientIp(), 20, 900,
        'Terlalu banyak percobaan. Coba lagi 15 menit lagi.');

    $db->beginTransaction();
    try {
        $stmt = $db->prepare('SELECT id FROM users WHERE email = :email LIMIT 1');
        $stmt->execute([':email' => $email]);
        $user = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$user) {
            $db->rollBack();
            sendResponse('error', 'Kode salah atau sudah lewat 10 menit. Cek lagi, atau minta kode baru.', null, 400);
        }

        $otpHash = hash('sha256', $otp);
        $tokenStmt = $db->prepare('SELECT id, attempts FROM password_reset_otps
                                   WHERE user_id = :user_id AND otp_hash = :otp_hash
                                     AND used_at IS NULL AND expires_at > NOW()
                                   ORDER BY id DESC LIMIT 1 FOR UPDATE');
        $tokenStmt->execute([':user_id' => (int)$user['id'], ':otp_hash' => $otpHash]);
        $token = $tokenStmt->fetch(PDO::FETCH_ASSOC);
        if (!$token) {
            $db->prepare('UPDATE password_reset_otps SET attempts = attempts + 1
                          WHERE user_id = :user_id AND used_at IS NULL')
               ->execute([':user_id' => (int)$user['id']]);
            $db->commit();
            sendResponse('error', 'Kode salah atau sudah lewat 10 menit. Cek lagi, atau minta kode baru.', null, 400);
        }
        if ((int)$token['attempts'] >= 5) {
            $db->rollBack();
            sendResponse('error', 'Kode ini sudah terlalu sering salah. Minta kode baru.', null, 429);
        }

        $passwordHash = password_hash($password, PASSWORD_BCRYPT);
        $db->prepare('UPDATE users SET password_hash = :password_hash, updated_at = NOW()
                      WHERE id = :id')
           ->execute([':password_hash' => $passwordHash, ':id' => (int)$user['id']]);
        $db->prepare('UPDATE password_reset_otps SET used_at = NOW()
                      WHERE id = :id')
           ->execute([':id' => (int)$token['id']]);
        $db->prepare('DELETE FROM user_sessions WHERE user_id = :user_id')
           ->execute([':user_id' => (int)$user['id']]);
        $db->commit();
        sendResponse('success', 'Password berhasil diperbarui. Silakan login kembali.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix password reset: ' . $exception->getMessage());
        sendResponse('error', 'Password baru belum tersimpan. Coba lagi.', null, 500);
    }
}

if ($action === 'change') {
    $user = requireUserRole($db, ['customer', 'technician', 'admin', 'manager']);
    $currentPassword = (string)($input['current_password'] ?? '');
    $newPassword = (string)($input['new_password'] ?? '');
    if ($currentPassword === '' || strlen($newPassword) < 8 || strlen($newPassword) > 72) {
        sendResponse('error', 'Isi password sekarang, lalu password baru 8 sampai 72 karakter.', null, 400);
    }
    $stmt = $db->prepare('SELECT password_hash FROM users WHERE id = :id LIMIT 1');
    $stmt->execute([':id' => $user['id']]);
    $hash = (string)$stmt->fetchColumn();
    if ($hash === '' || !password_verify($currentPassword, $hash)) {
        sendResponse('error', 'Password sekarang salah. Coba ketik ulang.', null, 403);
    }
    $newHash = password_hash($newPassword, PASSWORD_DEFAULT);
    $db->prepare('UPDATE users SET password_hash = :hash, updated_at = NOW() WHERE id = :id')
       ->execute([':hash' => $newHash, ':id' => $user['id']]);
    $currentToken = getBearerToken();
    if ($currentToken !== null) {
        $db->prepare('DELETE FROM user_sessions WHERE user_id = :id AND token_hash <> :token_hash')
           ->execute([':id' => $user['id'], ':token_hash' => hash('sha256', $currentToken)]);
    }
    sendResponse('success', 'Password berhasil diubah.', null);
}

sendResponse('error', 'Aksi reset password tidak valid.', null, 400);
