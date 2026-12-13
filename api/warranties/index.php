<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';
require_once __DIR__ . '/../helpers/notifications.php';

$db = (new Database())->getConnection();
$user = requireUserRole($db, ['customer', 'admin', 'manager']);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $sql = 'SELECT w.id, w.service_request_id, w.starts_at, w.ends_at, w.terms, w.status,
                   sr.customer_id, sr.device_name, sc.name AS service_name,
                   (SELECT wc.id FROM warranty_claims wc WHERE wc.warranty_id = w.id
                    ORDER BY wc.id DESC LIMIT 1) AS claim_id,
                   (SELECT wc.description FROM warranty_claims wc WHERE wc.warranty_id = w.id
                    ORDER BY wc.id DESC LIMIT 1) AS claim_description,
                   (SELECT wc.status FROM warranty_claims wc WHERE wc.warranty_id = w.id
                    ORDER BY wc.id DESC LIMIT 1) AS claim_status
            FROM warranties w
            JOIN service_requests sr ON sr.id = w.service_request_id
            JOIN service_categories sc ON sc.id = sr.category_id';
    if ($user['role'] === 'customer') {
        $sql .= ' WHERE sr.customer_id = :customer_id';
    }
    $sql .= ' ORDER BY w.ends_at DESC';
    $stmt = $db->prepare($sql);
    $stmt->execute($user['role'] === 'customer' ? [':customer_id' => $user['id']] : []);
    sendResponse('success', 'Garansi servis berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode GET atau POST.', null, 405);
}
$input = getRequestData();
$action = $input['action'] ?? 'claim';
if ($action === 'claim' && $user['role'] === 'customer') {
    $warrantyId = filter_var($input['warranty_id'] ?? null, FILTER_VALIDATE_INT);
    $description = trim((string)($input['description'] ?? ''));
    $problem = match (true) {
        !$warrantyId || $warrantyId < 1 => 'Garansi ini tidak ditemukan.',
        $description === '' => 'Ceritakan dulu masalah yang muncul lagi.',
        mb_strlen($description) > 5000 => 'Keterangannya maksimal 5.000 karakter.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
    }
    $db->beginTransaction();
    try {
        $stmt = $db->prepare(
            'SELECT w.id, w.ends_at, w.status, w.service_request_id FROM warranties w
             JOIN service_requests sr ON sr.id = w.service_request_id
             WHERE w.id = :id AND sr.customer_id = :customer_id FOR UPDATE'
        );
        $stmt->execute([':id' => $warrantyId, ':customer_id' => $user['id']]);
        $warranty = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$warranty || $warranty['status'] !== 'active' ||
            $warranty['ends_at'] < date('Y-m-d')) {
            $db->rollBack();
            sendResponse('error', 'Garansi ini sudah lewat atau sudah diklaim.', null, 409);
        }
        $claim = $db->prepare(
            'INSERT INTO warranty_claims (warranty_id, customer_id, description)
             VALUES (:warranty_id, :customer_id, :description)'
        );
        $claim->execute([
            ':warranty_id' => $warrantyId,
            ':customer_id' => $user['id'],
            ':description' => $description,
        ]);
        $claimId = (int)$db->lastInsertId();
        $db->prepare('UPDATE warranties SET status = "claimed" WHERE id = :id')
            ->execute([':id' => $warrantyId]);
        notifyUsers($db, staffUserIds($db), (int)$warranty['service_request_id'], 'Klaim garansi baru',
            sprintf('Pesanan #%d: %s', (int)$warranty['service_request_id'],
                mb_strlen($description) > 140 ? mb_substr($description, 0, 137) . '...' : $description),
            'warranty');
        $db->commit();
        sendResponse('success', 'Klaim garansi dikirim untuk ditinjau admin.', [
            'id' => $claimId,
            'status' => 'pending',
        ], 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix warranty claim: ' . $exception->getMessage());
        sendResponse('error', 'Klaim Anda belum terkirim. Coba lagi.', null, 500);
    }
}

if ($action === 'decide' && in_array($user['role'], ['admin', 'manager'], true)) {
    $claimId = filter_var($input['claim_id'] ?? null, FILTER_VALIDATE_INT);
    $decision = $input['decision'] ?? '';
    $notes = trim((string)($input['decision_notes'] ?? ''));
    $problem = match (true) {
        !$claimId || $claimId < 1 => 'Klaim ini tidak ditemukan.',
        !in_array($decision, ['approved', 'rejected'], true) => 'Pilih setujui atau tolak untuk klaim ini.',
        mb_strlen($notes) > 500 => 'Catatannya maksimal 500 karakter.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
    }
    $db->beginTransaction();
    try {
        $claim = $db->prepare(
            'SELECT wc.id, wc.warranty_id, wc.status, wc.customer_id, w.service_request_id
             FROM warranty_claims wc JOIN warranties w ON w.id = wc.warranty_id
             WHERE wc.id = :id FOR UPDATE'
        );
        $claim->execute([':id' => $claimId]);
        $row = $claim->fetch(PDO::FETCH_ASSOC);
        if (!$row || $row['status'] !== 'pending') {
            $db->rollBack();
            sendResponse('error', 'Klaim ini sudah diputuskan. Muat ulang daftarnya.', null, 409);
        }
        $db->prepare(
            'UPDATE warranty_claims SET status = :status, decision_notes = :notes,
             decided_by = :decided_by, decided_at = NOW() WHERE id = :id'
        )->execute([
            ':status' => $decision,
            ':notes' => $notes ?: null,
            ':decided_by' => $user['id'],
            ':id' => $claimId,
        ]);
        if ($decision === 'rejected') {
            $db->prepare('UPDATE warranties SET status = "active" WHERE id = :id')
                ->execute([':id' => $row['warranty_id']]);
        }
        notifyUsers($db, [(int)$row['customer_id']], (int)$row['service_request_id'],
            $decision === 'approved' ? 'Klaim garansi disetujui' : 'Klaim garansi ditolak',
            $decision === 'approved'
                ? sprintf('Klaim untuk pesanan #%d disetujui. Jadwal perbaikannya kami atur lewat chat pesanan itu.',
                    (int)$row['service_request_id'])
                : sprintf('Klaim untuk pesanan #%d belum bisa kami terima.%s', (int)$row['service_request_id'],
                    $notes !== '' ? ' Alasannya: ' . $notes : ''),
            'warranty');
        $db->commit();
        sendResponse('success', 'Keputusan klaim garansi disimpan.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix warranty decision: ' . $exception->getMessage());
        sendResponse('error', 'Keputusan klaim belum tersimpan. Coba lagi.', null, 500);
    }
}

sendResponse('error', 'Akun Anda tidak punya izin untuk ini.', null, 403);
