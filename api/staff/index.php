<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';

$db = (new Database())->getConnection();
requireUserRole($db, ['admin']);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $stmt = $db->query(
        'SELECT u.id, u.name, u.email, u.role, tp.service_area, tp.phone, tp.is_available,
                GROUP_CONCAT(DISTINCT ts.category_id ORDER BY ts.category_id) AS skill_ids
         FROM users u LEFT JOIN technician_profiles tp ON tp.user_id = u.id
         LEFT JOIN technician_skills ts ON ts.technician_id = u.id
         WHERE u.role IN ("technician", "admin", "manager")
         GROUP BY u.id, u.name, u.email, u.role, tp.service_area, tp.phone, tp.is_available
         ORDER BY u.name'
    );
    sendResponse('success', 'Data staf berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode GET atau POST.', null, 405);
}

$input = getRequestData();
$action = $input['action'] ?? 'create';
$staffId = filter_var($input['id'] ?? null, FILTER_VALIDATE_INT);
if ($action === 'update_technician') {
    $area = trim((string)($input['service_area'] ?? ''));
    $phone = trim((string)($input['phone'] ?? ''));
    $available = filter_var($input['is_available'] ?? null, FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
    $skills = $input['skill_ids'] ?? [];
    $problem = match (true) {
        !$staffId || $staffId < 1 => 'Teknisi ini tidak ditemukan. Muat ulang daftarnya.',
        $area === '' || mb_strlen($area) > 120 => 'Pilih dulu area kerjanya.',
        mb_strlen($phone) > 30 => 'Nomor HP maksimal 30 karakter.',
        $available === null => 'Pilih dulu teknisinya aktif atau tidak.',
        !is_array($skills) || $skills === [] => 'Pilih minimal satu keahlian.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
    }
    $skillIds = [];
    foreach ($skills as $skillId) {
        $validId = filter_var($skillId, FILTER_VALIDATE_INT);
        if ($validId === false || $validId === null || $validId < 1) {
            sendResponse('error', 'Salah satu keahlian tidak ada di daftar layanan. Muat ulang halaman ini.', null, 400);
        }
        $skillIds[] = (int)$validId;
    }
    $skillIds = array_values(array_unique($skillIds));
    $db->beginTransaction();
    try {
        $profile = $db->prepare(
            'UPDATE technician_profiles tp JOIN users u ON u.id = tp.user_id
             SET tp.service_area = :area, tp.phone = :phone, tp.is_available = :available
             WHERE tp.user_id = :id AND u.role = "technician"'
        );
        $profile->execute([
            ':area' => $area,
            ':phone' => $phone ?: null,
            ':available' => $available ? 1 : 0,
            ':id' => $staffId,
        ]);
        if (!$profile->rowCount()) {
            $exists = $db->prepare(
                'SELECT user_id FROM technician_profiles WHERE user_id = :id'
            );
            $exists->execute([':id' => $staffId]);
            if ($exists->fetchColumn() === false) {
                $db->rollBack();
                sendResponse('error', 'Teknisi ini tidak ditemukan. Muat ulang daftarnya.', null, 404);
            }
        }
        $db->prepare('DELETE FROM technician_skills WHERE technician_id = :id')
            ->execute([':id' => $staffId]);
        $insertSkill = $db->prepare(
            'INSERT INTO technician_skills (technician_id, category_id)
             VALUES (:technician_id, :category_id)'
        );
        foreach ($skillIds as $skillId) {
            $insertSkill->execute([
                ':technician_id' => $staffId,
                ':category_id' => $skillId,
            ]);
        }
        $db->commit();
        sendResponse('success', 'Profil teknisi diperbarui.', null);
    } catch (PDOException $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        if ((string)$exception->getCode() === '23000') {
            sendResponse('error', 'Salah satu keahlian tidak ada di daftar layanan. Muat ulang halaman ini.', null, 409);
        }
        error_log('SerFix technician update: ' . $exception->getMessage());
        sendResponse('error', 'Perubahan teknisi ini belum tersimpan. Coba lagi.', null, 500);
    }
}
if ($action !== 'create') {
    sendResponse('error', 'Aksi tidak dikenal.', null, 400);
}
$name = trim((string)($input['name'] ?? ''));
$email = strtolower(trim((string)($input['email'] ?? '')));
$password = $input['password'] ?? '';
$role = $input['role'] ?? '';
$area = trim((string)($input['service_area'] ?? ''));
$phone = trim((string)($input['phone'] ?? ''));
$skills = $input['skill_ids'] ?? [];
if (!is_array($skills)) {
    $skills = [];
}
$problem = match (true) {
    $name === '' || mb_strlen($name) > 100 => 'Isi dulu namanya, maksimal 100 karakter.',
    !filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 150 =>
        'Tulis email lengkap, misalnya nama@email.com.',
    !is_string($password) || strlen($password) < 8 || strlen($password) > 72 =>
        'Password harus 8 sampai 72 karakter.',
    !in_array($role, ['technician', 'admin', 'manager'], true) => 'Pilih dulu perannya.',
    mb_strlen($phone) > 30 => 'Nomor HP maksimal 30 karakter.',
    $role === 'technician' && ($area === '' || mb_strlen($area) > 120) => 'Pilih dulu area kerja teknisinya.',
    $role === 'technician' && $skills === [] => 'Pilih minimal satu keahlian untuk teknisinya.',
    default => null,
};
if ($problem !== null) {
    sendResponse('error', $problem, null, 400);
}

$skillIds = [];
foreach ($skills as $skillId) {
    $validId = filter_var($skillId, FILTER_VALIDATE_INT);
    if ($validId === false || $validId === null || $validId < 1) {
        sendResponse('error', 'Salah satu keahlian tidak ada di daftar layanan. Muat ulang halaman ini.', null, 400);
    }
    $skillIds[] = (int)$validId;
}
$skillIds = array_values(array_unique($skillIds));

$db->beginTransaction();
try {
    $stmt = $db->prepare(
        'INSERT INTO users (name, email, password_hash, role)
         VALUES (:name, :email, :password_hash, :role)'
    );
    $stmt->execute([
        ':name' => $name,
        ':email' => $email,
        ':password_hash' => password_hash($password, PASSWORD_DEFAULT),
        ':role' => $role,
    ]);
    $userId = (int)$db->lastInsertId();
    if ($role === 'technician') {
        $profile = $db->prepare(
            'INSERT INTO technician_profiles (user_id, service_area, phone)
             VALUES (:user_id, :area, :phone)'
        );
        $profile->execute([':user_id' => $userId, ':area' => $area, ':phone' => $phone ?: null]);
        $skillStmt = $db->prepare(
            'INSERT INTO technician_skills (technician_id, category_id) VALUES (:user_id, :category_id)'
        );
        foreach ($skillIds as $skillId) {
            $skillStmt->execute([':user_id' => $userId, ':category_id' => $skillId]);
        }
    }
    $db->commit();
    sendResponse('success', 'Akun staf berhasil dibuat.', ['id' => $userId, 'role' => $role], 201);
} catch (PDOException $exception) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    if ((string)$exception->getCode() === '23000') {
        // 1062 = email kembar; sisanya keahlian yang layanannya tidak ada.
        sendResponse('error', (int)($exception->errorInfo[1] ?? 0) === 1062
            ? 'Email ini sudah dipakai akun lain.'
            : 'Salah satu keahlian tidak ada di daftar layanan. Muat ulang halaman ini.', null, 409);
    }
    error_log('SerFix staff create: ' . $exception->getMessage());
    sendResponse('error', 'Akun ini belum dibuat. Coba lagi.', null, 500);
}
