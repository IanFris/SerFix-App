<?php
require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse("error", "Metode request tidak didukung. Gunakan POST.", null, 405);
}

$input = getRequestData();
$emailInput = $input['email'] ?? '';
$passwordInput = $input['password'] ?? '';
$otpInput = trim((string)($input['otp'] ?? ''));
if (!is_string($emailInput) || !is_string($passwordInput)) {
    sendResponse("error", "Isi email dan password dulu.", null, 400);
}
$email = trim($emailInput);
$password = trim($passwordInput);

function base32DecodeSecret(string $secret): string
{
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    $secret = strtoupper(preg_replace('/[^A-Z2-7]/', '', $secret));
    $bits = '';
    foreach (str_split($secret) as $character) {
        $index = strpos($alphabet, $character);
        if ($index === false) return '';
        $bits .= str_pad(decbin($index), 5, '0', STR_PAD_LEFT);
    }
    $value = '';
    foreach (str_split($bits, 8) as $byte) {
        if (strlen($byte) === 8) $value .= chr(bindec($byte));
    }
    return $value;
}

function verifyTotp(string $secret, string $code, int $window = 1): bool
{
    if (!preg_match('/^\d{6}$/', $code)) return false;
    $key = base32DecodeSecret($secret);
    if ($key === '') return false;
    $time = (int)floor(time() / 30);
    for ($i = -$window; $i <= $window; $i++) {
        $counter = pack('N*', 0, $time + $i);
        $hash = hash_hmac('sha1', $counter, $key, true);
        $offset = ord(substr($hash, -1)) & 0x0f;
        $truncated = unpack('N', substr($hash, $offset, 4))[1] & 0x7fffffff;
        if (str_pad((string)($truncated % 1000000), 6, '0', STR_PAD_LEFT) === $code) return true;
    }
    return false;
}

if (empty($email) || empty($password)) {
    sendResponse("error", "Isi email dan password dulu.", null, 400);
}

$db = (new Database())->getConnection();

try {
    $ip = $_SERVER['REMOTE_ADDR'] ?? 'unknown';
    $failed = $db->prepare('SELECT COUNT(*) FROM login_attempts
                            WHERE (email=:email OR ip_address=:ip)
                              AND successful=0 AND created_at >= DATE_SUB(NOW(), INTERVAL 15 MINUTE)');
    $failed->execute([':email' => $email, ':ip' => $ip]);
    if ((int)$failed->fetchColumn() >= 10) {
        sendResponse("error", "Terlalu banyak percobaan masuk yang salah. Coba lagi 15 menit lagi.", null, 429);
    }

    $stmt = $db->prepare("SELECT id, name, email, password_hash, role,
                                 two_factor_enabled, two_factor_secret
                          FROM users WHERE email = :email LIMIT 1");
    $stmt->execute([':email' => $email]);
    $user = $stmt->fetch();

    if (!$user || !password_verify($password, $user['password_hash'])) {
        $db->prepare('INSERT INTO login_attempts (email,ip_address,successful)
                      VALUES (:email,:ip,0)')
           ->execute([':email' => $email, ':ip' => $ip]);
        sendResponse("error", "Email atau password salah. Coba cek lagi.", null, 401);
    }

    if ((int)$user['two_factor_enabled'] === 1) {
        // Passwordnya sudah benar; tinggal kode 6 angkanya. Aplikasi membuka
        // kolom kode begitu pesannya menyebut "authenticator", jadi langkah
        // ini belum dihitung sebagai percobaan gagal.
        if ($otpInput === '') {
            sendResponse("error", "Masukkan 6 angka dari aplikasi authenticator Anda.", null, 401);
        }
        if (!verifyTotp((string)$user['two_factor_secret'], $otpInput)) {
            $db->prepare('INSERT INTO login_attempts (email,ip_address,successful)
                          VALUES (:email,:ip,0)')
               ->execute([':email' => $email, ':ip' => $ip]);
            sendResponse("error", "Kode authenticator salah atau sudah berganti. Coba kode yang terbaru.", null, 401);
        }
    }

    $db->prepare('INSERT INTO login_attempts (email,ip_address,successful)
                  VALUES (:email,:ip,1)')
       ->execute([':email' => $email, ':ip' => $ip]);
    $token = createUserSession($db, (int)$user['id']);
    sendResponse("success", "Login berhasil.", [
        "user" => [
            "id"    => (int)$user['id'],
            "name"  => $user['name'],
            "email" => $user['email'],
            "role" => $user['role']
        ],
        "token" => $token
    ]);
} catch (PDOException $e) {
    error_log($e->getMessage());
    sendResponse("error", "Server SerFix sedang bermasalah. Coba lagi beberapa menit lagi.", null, 500);
}
?>
