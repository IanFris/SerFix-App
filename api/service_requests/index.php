<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';
require_once __DIR__ . '/../helpers/format.php';
require_once __DIR__ . '/../helpers/notifications.php';
require_once __DIR__ . '/../helpers/rewards.php';

function request_datetime(mixed $value): ?string
{
    if (!is_string($value) || trim($value) === '') {
        return null;
    }

    try {
        return (new DateTimeImmutable($value))->format('Y-m-d H:i:s');
    } catch (Throwable) {
        return null;
    }
}

function request_add_event(PDO $db, int $requestId, ?int $actorId, string $type, string $description): void
{
    $stmt = $db->prepare(
        'INSERT INTO service_request_events (service_request_id, actor_id, event_type, description)
         VALUES (:request_id, :actor_id, :event_type, :description)'
    );
    $stmt->execute([
        ':request_id' => $requestId,
        ':actor_id' => $actorId,
        ':event_type' => $type,
        ':description' => $description,
    ]);
}

function request_add_notification(PDO $db, int $userId, int $requestId, string $title, string $message): void
{
    notifyUsers($db, [$userId], $requestId, $title, $message, 'request');
}

function request_list_query(): string
{
    return 'SELECT sr.id, sr.customer_id, customer.name AS customer_name,
                   sr.technician_id, technician.name AS technician_name,
                   sr.category_id, sr.asset_id, sc.name AS service_name, sc.warranty_months,
                   sr.device_name, sr.issue_description, sr.service_address, sr.service_area,
                   sr.requested_at, sr.duration_minutes, sr.status,
                   sr.estimate_amount, sr.voucher_code, sr.discount_amount,
                   sr.final_amount, sr.estimate_approved_at,
                   wo.id AS work_order_id, wo.diagnosis, wo.work_description,
                   wo.technician_notes, wo.started_at, wo.completed_at,
                   COALESCE((SELECT p.status FROM payments p
                             WHERE p.service_request_id = sr.id
                             ORDER BY p.id DESC LIMIT 1), "unpaid") AS payment_status,
                   (SELECT SUM(wop.quantity) FROM work_order_parts wop
                    WHERE wop.work_order_id = wo.id) AS parts_count,
                   warranty.starts_at AS warranty_starts_at,
                   warranty.ends_at AS warranty_ends_at,
                   warranty.status AS warranty_status,
                   tracking.status AS tracking_status,
                   tracking.eta_minutes AS tracking_eta_minutes,
                   review.rating AS review_rating
            FROM service_requests sr
            JOIN users customer ON customer.id = sr.customer_id
            LEFT JOIN users technician ON technician.id = sr.technician_id
            JOIN service_categories sc ON sc.id = sr.category_id
            LEFT JOIN work_orders wo ON wo.service_request_id = sr.id
            LEFT JOIN warranties warranty ON warranty.service_request_id = sr.id
            LEFT JOIN service_tracking tracking ON tracking.service_request_id = sr.id
            LEFT JOIN service_reviews review ON review.service_request_id = sr.id';
}

$db = (new Database())->getConnection();
$user = requireUserRole($db, ['customer', 'technician', 'admin', 'manager']);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $requestId = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);
    $sql = request_list_query();
    $conditions = [];
    $params = [];

    if ($user['role'] === 'customer') {
        $conditions[] = 'sr.customer_id = :user_id';
        $params[':user_id'] = $user['id'];
    } elseif ($user['role'] === 'technician') {
        $conditions[] = 'sr.technician_id = :user_id';
        $params[':user_id'] = $user['id'];
    }
    if ($requestId !== false && $requestId !== null) {
        $conditions[] = 'sr.id = :request_id';
        $params[':request_id'] = $requestId;
    }
    $status = trim((string)($_GET['status'] ?? ''));
    if ($status !== '') {
        $allowedStatuses = ['requested','assigned','in_progress','waiting_approval','completed','cancelled'];
        if (in_array($status, $allowedStatuses, true)) {
            $conditions[] = 'sr.status = :status';
            $params[':status'] = $status;
        }
    }
    $categoryId = filter_input(INPUT_GET, 'category_id', FILTER_VALIDATE_INT);
    if ($categoryId !== false && $categoryId !== null) {
        $conditions[] = 'sr.category_id = :category_id';
        $params[':category_id'] = $categoryId;
    }
    $area = trim((string)($_GET['area'] ?? ''));
    if ($area !== '') {
        $conditions[] = 'LOWER(sr.service_area) LIKE LOWER(:area)';
        $params[':area'] = '%' . $area . '%';
    }
    $search = trim((string)($_GET['search'] ?? ''));
    if ($search !== '') {
        // Tanpa emulasi prepare, satu nama parameter hanya boleh dipakai
        // sekali, jadi tiap kolom punya parameternya sendiri.
        $columns = ['sr.device_name', 'sr.issue_description', 'sc.name',
                    'customer.name', 'CAST(sr.id AS CHAR)'];
        $matches = [];
        foreach ($columns as $index => $column) {
            $matches[] = "LOWER($column) LIKE LOWER(:search$index)";
            $params[":search$index"] = '%' . $search . '%';
        }
        $conditions[] = '(' . implode(' OR ', $matches) . ')';
    }
    $dateFrom = trim((string)($_GET['date_from'] ?? ''));
    if (preg_match('/^\d{4}-\d{2}-\d{2}$/', $dateFrom)) {
        $conditions[] = 'sr.requested_at >= :date_from';
        $params[':date_from'] = $dateFrom . ' 00:00:00';
    }
    $dateTo = trim((string)($_GET['date_to'] ?? ''));
    if (preg_match('/^\d{4}-\d{2}-\d{2}$/', $dateTo)) {
        $conditions[] = 'sr.requested_at <= :date_to';
        $params[':date_to'] = $dateTo . ' 23:59:59';
    }
    if ($conditions !== []) {
        $sql .= ' WHERE ' . implode(' AND ', $conditions);
    }
    $sql .= ' ORDER BY sr.requested_at DESC, sr.id DESC';
    $limit = filter_input(INPUT_GET, 'limit', FILTER_VALIDATE_INT);
    $offset = filter_input(INPUT_GET, 'offset', FILTER_VALIDATE_INT);
    if ($limit !== false && $limit !== null && $limit > 0) {
        $safeLimit = min(100, (int)$limit);
        $safeOffset = ($offset !== false && $offset !== null && $offset >= 0) ? (int)$offset : 0;
        $sql .= " LIMIT $safeLimit OFFSET $safeOffset";
    }
    if ($requestId === false) {
        sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 400);
    }
    $stmt = $db->prepare($sql);
    $stmt->execute($params);
    $requests = $stmt->fetchAll(PDO::FETCH_ASSOC);
    if ($requestId !== null && $requests === []) {
        sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 404);
    }

    foreach ($requests as &$request) {
        $request['id'] = (int)$request['id'];
        $request['customer_id'] = (int)$request['customer_id'];
        $request['technician_id'] = $request['technician_id'] === null ? null : (int)$request['technician_id'];
        $request['category_id'] = (int)$request['category_id'];
        $request['asset_id'] = $request['asset_id'] === null ? null : (int)$request['asset_id'];
        $request['estimate_amount'] = (float)$request['estimate_amount'];
        $request['discount_amount'] = (float)($request['discount_amount'] ?? 0);
        $request['final_amount'] = $request['final_amount'] === null ? null : (float)$request['final_amount'];
        $request['duration_minutes'] = (int)$request['duration_minutes'];
        $request['parts_count'] = (int)($request['parts_count'] ?? 0);
        $request['events'] = [];
        $parts = $db->prepare(
            'SELECT p.id, p.sku, p.name, wop.quantity, wop.unit_price
             FROM work_order_parts wop JOIN parts p ON p.id = wop.part_id
             JOIN work_orders wo ON wo.id = wop.work_order_id
             WHERE wo.service_request_id = :request_id ORDER BY p.name'
        );
        $parts->execute([':request_id' => $request['id']]);
        $request['parts'] = $parts->fetchAll(PDO::FETCH_ASSOC);
        if ($requestId !== null) {
            $events = $db->prepare(
                'SELECT event_type, description, created_at FROM service_request_events
                 WHERE service_request_id = :request_id ORDER BY id DESC'
            );
            $events->execute([':request_id' => $requestId]);
            $request['events'] = $events->fetchAll(PDO::FETCH_ASSOC);
            $payments = $db->prepare(
                'SELECT id, amount, method, status, reference, paid_at, created_at
                 FROM payments WHERE service_request_id = :request_id ORDER BY id DESC'
            );
            $payments->execute([':request_id' => $requestId]);
            $request['payments'] = $payments->fetchAll(PDO::FETCH_ASSOC);
        }
    }
    unset($request);
    sendResponse('success', 'Pengajuan servis berhasil diambil.', $requestId !== null ? $requests[0] : $requests);
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode GET atau POST.', null, 405);
}

$input = getRequestData();
$action = $input['action'] ?? 'create';
if (!is_string($action)) {
    sendResponse('error', 'Aksi tidak dikenal.', null, 400);
}

if ($action === 'create') {
    if ($user['role'] !== 'customer') {
        sendResponse('error', 'Hanya akun pelanggan yang bisa memesan servis.', null, 403);
    }
    $categoryId = filter_var($input['category_id'] ?? null, FILTER_VALIDATE_INT);
    $deviceName = trim((string)($input['device_name'] ?? ''));
    $issue = trim((string)($input['issue_description'] ?? ''));
    $address = trim((string)($input['service_address'] ?? ''));
    $area = trim((string)($input['service_area'] ?? ''));
    $requestedAt = request_datetime($input['requested_at'] ?? null);
    $problem = match (true) {
        !$categoryId => 'Pilih dulu layanan yang Anda butuhkan.',
        $deviceName === '' || mb_strlen($deviceName) > 160 =>
            'Tulis nama perangkatnya, maksimal 160 karakter.',
        $issue === '' || mb_strlen($issue) > 5000 =>
            'Ceritakan keluhannya, maksimal 5.000 karakter.',
        $address === '' || mb_strlen($address) > 500 =>
            'Tulis alamat lengkapnya, maksimal 500 karakter.',
        $area === '' || mb_strlen($area) > 120 => 'Pilih dulu area layanannya.',
        $requestedAt === null => 'Pilih dulu hari dan jam kedatangan teknisi.',
        new DateTimeImmutable($requestedAt) <= new DateTimeImmutable() =>
            'Jadwal itu sudah lewat. Pilih waktu lain.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
    }
    $category = $db->prepare(
        'SELECT base_fee, default_duration_minutes FROM service_categories
         WHERE id = :id AND is_active = 1 LIMIT 1'
    );
    $category->execute([':id' => $categoryId]);
    $service = $category->fetch(PDO::FETCH_ASSOC);
    if (!$service) {
        sendResponse('error', 'Layanan ini sedang tidak bisa dipesan. Pilih layanan lain.', null, 404);
    }
    $assetId = filter_var($input['asset_id'] ?? null, FILTER_VALIDATE_INT);
    if ($assetId !== false && $assetId !== null && $assetId > 0) {
        $assetCheck = $db->prepare('SELECT id FROM customer_assets WHERE id = :id AND customer_id = :customer_id');
        $assetCheck->execute([':id' => $assetId, ':customer_id' => $user['id']]);
        if ($assetCheck->fetchColumn() === false) {
            sendResponse('error', 'Perangkat ini sudah tidak ada di daftar Anda. Pilih yang lain.', null, 404);
        }
    } else {
        $assetId = null;
    }
    $voucherCodeInput = trim((string)($input['voucher_code'] ?? ''));
    $baseFee = (float)$service['base_fee'];
    $voucherRow = null;
    $discountAmount = 0.0;
    if ($voucherCodeInput !== '') {
        $voucherErr = null;
        $validated = serfixValidateVoucher($db, $voucherCodeInput, $baseFee, $voucherErr);
        if ($validated === null) {
            sendResponse('error', $voucherErr ?? 'Voucher ini tidak bisa dipakai.', null, 400);
        }
        $voucherRow = $validated['voucher'];
        $discountAmount = $validated['discount'];
    }
    $initialEstimate = max(0.0, $baseFee - $discountAmount);
    $db->beginTransaction();
    try {
        if ($voucherRow !== null) {
            $lockedVoucher = $db->prepare(
                'SELECT id, usage_limit, used_count FROM promo_vouchers WHERE id = :id FOR UPDATE'
            );
            $lockedVoucher->execute([':id' => (int)$voucherRow['id']]);
            $locked = $lockedVoucher->fetch(PDO::FETCH_ASSOC);
            if (!$locked || ($locked['usage_limit'] !== null && (int)$locked['used_count'] >= (int)$locked['usage_limit'])) {
                $db->rollBack();
                sendResponse('error', 'Voucher ini sudah habis dipakai.', null, 409);
            }
        }
        $stmt = $db->prepare(
            'INSERT INTO service_requests
             (customer_id, category_id, asset_id, device_name, issue_description, service_address,
              service_area, requested_at, duration_minutes, estimate_amount, voucher_code, discount_amount)
             VALUES (:customer_id, :category_id, :asset_id, :device_name, :issue, :address,
                     :area, :requested_at, :duration, :estimate, :voucher_code, :discount_amount)'
        );
        $stmt->execute([
            ':customer_id' => $user['id'],
            ':category_id' => $categoryId,
            ':asset_id' => $assetId,
            ':device_name' => $deviceName,
            ':issue' => $issue,
            ':address' => $address,
            ':area' => $area,
            ':requested_at' => $requestedAt,
            ':duration' => (int)$service['default_duration_minutes'],
            ':estimate' => $initialEstimate,
            ':voucher_code' => $voucherRow !== null ? $voucherRow['code'] : null,
            ':discount_amount' => $discountAmount,
        ]);
        $id = (int)$db->lastInsertId();
        if ($voucherRow !== null) {
            $db->prepare(
                'INSERT INTO voucher_usages (voucher_id, customer_id, service_request_id, discount_amount)
                 VALUES (:voucher_id, :customer_id, :request_id, :discount)'
            )->execute([
                ':voucher_id' => (int)$voucherRow['id'],
                ':customer_id' => $user['id'],
                ':request_id' => $id,
                ':discount' => $discountAmount,
            ]);
            $db->prepare('UPDATE promo_vouchers SET used_count = used_count + 1 WHERE id = :id')
               ->execute([':id' => (int)$voucherRow['id']]);
        }
        request_add_event($db, $id, $user['id'], 'requested',
            sprintf('Pesanan dibuat untuk %s.', formatSchedule($requestedAt)));
        notifyUsers($db, staffUserIds($db), $id, 'Pesanan baru',
            sprintf('Pesanan #%d: %s di %s, %s. Belum ada teknisinya.', $id, $deviceName, $area,
                formatSchedule($requestedAt)), 'request');
        $db->commit();
        sendResponse('success', 'Pengajuan servis berhasil dibuat.', ['id' => $id], 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix request create: ' . $exception->getMessage());
        sendResponse('error', 'Pesanan Anda belum tersimpan. Coba kirim lagi.', null, 500);
    }
}

$requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);
if ($requestId === false || $requestId === null || $requestId < 1) {
    sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 400);
}

if ($action === 'assign') {
    if ($user['role'] !== 'admin') {
        sendResponse('error', 'Hanya admin yang bisa menugaskan teknisi.', null, 403);
    }
    $technicianId = filter_var($input['technician_id'] ?? null, FILTER_VALIDATE_INT);
    $scheduledAt = request_datetime($input['scheduled_at'] ?? null);
    $problem = match (true) {
        !$technicianId => 'Pilih dulu teknisinya.',
        $scheduledAt === null => 'Pilih dulu hari dan jam kedatangan teknisi.',
        new DateTimeImmutable($scheduledAt) <= new DateTimeImmutable() =>
            'Jadwal itu sudah lewat. Pilih waktu lain.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
    }
    $db->beginTransaction();
    try {
        $requestStmt = $db->prepare(
            'SELECT * FROM service_requests WHERE id = :id FOR UPDATE'
        );
        $requestStmt->execute([':id' => $requestId]);
        $request = $requestStmt->fetch(PDO::FETCH_ASSOC);
        if (!$request || $request['status'] !== 'requested') {
            $db->rollBack();
            sendResponse('error', 'Pesanan ini sudah punya teknisi atau sudah dibatalkan. Muat ulang daftarnya.', null, 409);
        }
        $technicianStmt = $db->prepare(
            'SELECT u.name FROM technician_profiles tp
             JOIN users u ON u.id = tp.user_id
             JOIN technician_skills ts ON ts.technician_id = tp.user_id
             WHERE tp.user_id = :technician_id AND u.role = "technician"
               AND tp.is_available = 1 AND ts.category_id = :category_id
               AND LOWER(TRIM(tp.service_area)) = LOWER(TRIM(:area))
             FOR UPDATE'
        );
        $technicianStmt->execute([
            ':technician_id' => $technicianId,
            ':category_id' => $request['category_id'],
            ':area' => $request['service_area'],
        ]);
        $technicianName = $technicianStmt->fetchColumn();
        if ($technicianName === false) {
            $db->rollBack();
            sendResponse('error', 'Teknisi ini sedang tidak aktif, atau area dan keahliannya tidak cocok dengan pesanan.', null, 409);
        }
        $conflictStmt = $db->prepare(
            'SELECT id FROM service_requests
             WHERE technician_id = :technician_id
               AND status IN ("assigned", "in_progress", "waiting_approval")
               AND requested_at < TIMESTAMPADD(MINUTE, :new_duration, :new_start)
               AND TIMESTAMPADD(MINUTE, duration_minutes, requested_at) > :slot_start
             LIMIT 1'
        );
        $conflictStmt->execute([
            ':technician_id' => $technicianId,
            ':new_duration' => (int)$request['duration_minutes'],
            ':new_start' => $scheduledAt,
            ':slot_start' => $scheduledAt,
        ]);
        if ($conflictStmt->fetchColumn() !== false) {
            $db->rollBack();
            sendResponse('error', sprintf('%s sudah punya pekerjaan lain di jam itu. Pilih jam atau teknisi lain.',
                $technicianName), null, 409);
        }
        $update = $db->prepare(
            'UPDATE service_requests SET technician_id = :technician_id,
             requested_at = :requested_at, status = "assigned" WHERE id = :id'
        );
        $update->execute([
            ':technician_id' => $technicianId,
            ':requested_at' => $scheduledAt,
            ':id' => $requestId,
        ]);
        $schedule = formatSchedule($scheduledAt);
        request_add_event($db, $requestId, $user['id'], 'assigned',
            sprintf('%s ditugaskan untuk %s.', $technicianName, $schedule));
        request_add_notification(
            $db,
            (int)$request['customer_id'],
            $requestId,
            'Teknisi sudah ditugaskan',
            sprintf('%s dijadwalkan datang %s untuk pesanan #%d.%s', $technicianName, $schedule, $requestId,
                $request['estimate_approved_at'] === null
                    ? sprintf(' Cek dan setujui dulu biayanya, %s.', formatRupiah((float)$request['estimate_amount']))
                    : '')
        );
        notifyUsers($db, [$technicianId], $requestId, 'Tugas baru',
            sprintf('Pesanan #%d: %s di %s, %s.', $requestId, (string)$request['device_name'],
                (string)$request['service_area'], $schedule), 'request');
        $db->commit();
        sendResponse('success', 'Teknisi berhasil ditugaskan.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix request assignment: ' . $exception->getMessage());
        sendResponse('error', 'Teknisinya belum tersimpan. Coba tugaskan lagi.', null, 500);
    }
}

if ($action === 'approve_estimate') {
    if ($user['role'] !== 'customer') {
        sendResponse('error', 'Hanya pelanggan yang bisa menyetujui biayanya.', null, 403);
    }
    $stmt = $db->prepare(
        'UPDATE service_requests SET status = "assigned", estimate_approved_at = NOW()
         WHERE id = :id AND customer_id = :customer_id
           AND status IN ("assigned", "waiting_approval")
           AND estimate_approved_at IS NULL'
    );
    $stmt->execute([':id' => $requestId, ':customer_id' => $user['id']]);
    if (!$stmt->rowCount()) {
        sendResponse('error', 'Tidak ada biaya yang menunggu persetujuan Anda. Muat ulang pesanannya.', null, 409);
    }
    $estimate = $db->prepare('SELECT estimate_amount FROM service_requests WHERE id = :id');
    $estimate->execute([':id' => $requestId]);
    $approvedAmount = formatRupiah((float)$estimate->fetchColumn());
    request_add_event($db, $requestId, $user['id'], 'estimate_approved',
        sprintf('Pelanggan menyetujui biaya %s.', $approvedAmount));
    notifyUsers($db, [requestParticipantIds($db, $requestId)['technician']], $requestId,
        'Biaya disetujui', sprintf('Pelanggan menyetujui %s untuk pesanan #%d. Servisnya bisa dikerjakan.',
            $approvedAmount, $requestId), 'estimate');
    sendResponse('success', 'Estimasi biaya disetujui.', null);
}

if ($action === 'cancel') {
    $where = $user['role'] === 'customer' ? ' AND customer_id = :user_id' : '';
    if (!in_array($user['role'], ['customer', 'admin'], true)) {
        sendResponse('error', 'Akun Anda tidak bisa membatalkan pesanan ini.', null, 403);
    }
    $db->beginTransaction();
    try {
        $request = $db->prepare(
            'SELECT id FROM service_requests WHERE id = :id
             AND status IN ("requested", "assigned", "waiting_approval")' . $where . ' FOR UPDATE'
        );
        $params = [':id' => $requestId];
        if ($user['role'] === 'customer') {
            $params[':user_id'] = $user['id'];
        }
        $request->execute($params);
        if ($request->fetchColumn() === false) {
            $db->rollBack();
            sendResponse('error', 'Pesanan ini tidak bisa dibatalkan lagi karena sedang dikerjakan, sudah selesai, atau sudah batal.', null, 409);
        }
        $workOrder = $db->prepare(
            'SELECT id FROM work_orders WHERE service_request_id = :request_id'
        );
        $workOrder->execute([':request_id' => $requestId]);
        $workOrderId = $workOrder->fetchColumn();
        if ($workOrderId !== false) {
            $parts = $db->prepare(
                'SELECT part_id, quantity FROM work_order_parts WHERE work_order_id = :work_order_id'
            );
            $parts->execute([':work_order_id' => $workOrderId]);
            $restore = $db->prepare(
                'UPDATE parts SET stock_quantity = stock_quantity + :quantity WHERE id = :id'
            );
            foreach ($parts->fetchAll(PDO::FETCH_ASSOC) as $part) {
                $restore->execute([':quantity' => (int)$part['quantity'], ':id' => (int)$part['part_id']]);
            }
            $db->prepare('DELETE FROM work_order_parts WHERE work_order_id = :id')
                ->execute([':id' => $workOrderId]);
        }
        $db->prepare('UPDATE service_requests SET status = "cancelled" WHERE id = :id')
            ->execute([':id' => $requestId]);
        $cancelledBy = $user['role'] === 'customer' ? 'pelanggan' : 'admin';
        request_add_event($db, $requestId, $user['id'], 'cancelled',
            sprintf('Pesanan dibatalkan oleh %s.', $cancelledBy));
        $participants = requestParticipantIds($db, $requestId);
        notifyUsers($db, [$participants['customer'], $participants['technician']], $requestId,
            'Pesanan dibatalkan', sprintf('Pesanan #%d dibatalkan oleh %s.', $requestId, $cancelledBy),
            'request', (int)$user['id']);
        $db->commit();
        sendResponse('success', 'Pengajuan servis dibatalkan.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix request cancellation: ' . $exception->getMessage());
        sendResponse('error', 'Pesanan ini belum dibatalkan. Coba lagi.', null, 500);
    }
}

sendResponse('error', 'Aksi tidak dikenal.', null, 400);
