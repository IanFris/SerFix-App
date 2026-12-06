<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $db = (new Database())->getConnection();
    $user = requireUserRole($db, ['customer', 'technician', 'admin', 'manager']);
    $includeInactive = ($user['role'] === 'admin') && (($_GET['include_inactive'] ?? '') === '1');
    $sql = 'SELECT id, slug, name, description, base_fee, default_duration_minutes, warranty_months, is_active
            FROM service_categories' . ($includeInactive ? '' : ' WHERE is_active = 1') . ' ORDER BY name';
    $stmt = $db->query($sql);
    sendResponse('success', 'Katalog layanan berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode GET atau POST.', null, 405);
}

$db = (new Database())->getConnection();
$user = requireUserRole($db, ['admin']);
$input = getRequestData();
$id = filter_var($input['id'] ?? null, FILTER_VALIDATE_INT);
$name = mb_substr(trim((string)($input['name'] ?? '')), 0, 120);
$slugInput = trim((string)($input['slug'] ?? ''));
$slugBase = strtolower(preg_replace('/[^a-zA-Z0-9]+/', '-', $slugInput !== '' ? $slugInput : $name) ?? '');
$slug = mb_substr(trim($slugBase, '-'), 0, 80);
$description = mb_substr(trim((string)($input['description'] ?? '')), 0, 500);
$baseFee = filter_var($input['base_fee'] ?? null, FILTER_VALIDATE_FLOAT);
$duration = filter_var($input['default_duration_minutes'] ?? 120, FILTER_VALIDATE_INT);
$warranty = filter_var($input['warranty_months'] ?? 0, FILTER_VALIDATE_INT);
$isActive = array_key_exists('is_active', $input) ? (bool)$input['is_active'] : true;

if ($name === '' || $slug === '' || $baseFee === false || $baseFee < 0 ||
    $duration === false || $duration < 30 || $duration > 720 ||
    $warranty === false || $warranty < 0 || $warranty > 60) {
    sendResponse('error', 'Data kategori layanan tidak valid.', null, 400);
}

try {
    if ($id !== false && $id !== null && $id > 0) {
        $stmt = $db->prepare(
            'UPDATE service_categories
             SET slug = :slug, name = :name, description = :description,
                 base_fee = :base_fee, default_duration_minutes = :duration,
                 warranty_months = :warranty, is_active = :active
             WHERE id = :id'
        );
        $stmt->execute([
            ':slug' => $slug,
            ':name' => $name,
            ':description' => $description,
            ':base_fee' => $baseFee,
            ':duration' => $duration,
            ':warranty' => $warranty,
            ':active' => $isActive ? 1 : 0,
            ':id' => $id,
        ]);
        sendResponse('success', 'Kategori layanan diperbarui.', null);
    }
    $stmt = $db->prepare(
        'INSERT INTO service_categories
         (slug, name, description, base_fee, default_duration_minutes, warranty_months, is_active)
         VALUES (:slug, :name, :description, :base_fee, :duration, :warranty, :active)'
    );
    $stmt->execute([
        ':slug' => $slug,
        ':name' => $name,
        ':description' => $description,
        ':base_fee' => $baseFee,
        ':duration' => $duration,
        ':warranty' => $warranty,
        ':active' => $isActive ? 1 : 0,
    ]);
    sendResponse('success', 'Kategori layanan ditambahkan.', ['id' => (int)$db->lastInsertId()], 201);
} catch (PDOException $exception) {
    if ((string)$exception->getCode() === '23000') {
        sendResponse('error', 'Slug kategori sudah digunakan.', null, 409);
    }
    error_log('SerFix catalog save: ' . $exception->getMessage());
    sendResponse('error', 'Kategori layanan gagal disimpan.', null, 500);
}
