<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';
require_once __DIR__ . '/../helpers/rate_limit.php';
require_once __DIR__ . '/../helpers/notifications.php';
require_once __DIR__ . '/../helpers/rewards.php';

$db = (new Database())->getConnection();
$user = requireUserRole($db, ['customer', 'admin', 'manager']);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $requestId = filter_input(INPUT_GET, 'request_id', FILTER_VALIDATE_INT);
    if ($requestId === false) {
        sendResponse('error', 'ID pengajuan tidak valid.', null, 400);
    }
    $sql = 'SELECT p.id, p.service_request_id, p.amount, p.method, p.status,
                   p.reference, p.paid_at, p.created_at, customer.name AS customer_name
            FROM payments p JOIN users customer ON customer.id = p.customer_id';
    $conditions = [];
    $params = [];
    if ($user['role'] === 'customer') {
        $conditions[] = 'p.customer_id = :customer_id';
        $params[':customer_id'] = $user['id'];
    }
    if ($requestId !== null) {
        $conditions[] = 'p.service_request_id = :request_id';
        $params[':request_id'] = $requestId;
    }
    if ($conditions !== []) {
        $sql .= ' WHERE ' . implode(' AND ', $conditions);
    }
    $sql .= ' ORDER BY p.id DESC';
    $stmt = $db->prepare($sql);
    $stmt->execute($params);
    sendResponse('success', 'Riwayat pembayaran berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode GET atau POST.', null, 405);
}
$input = getRequestData();
$action = $input['action'] ?? '';
if (in_array($action, ['create', 'gateway_create'], true)) {
    enforceRateLimit($db, 'payment:' . $user['id'], 10, 600,
        'Terlalu banyak percobaan pembayaran. Coba lagi dalam 10 menit.');
}
if (!is_string($action)) {
    sendResponse('error', 'Aksi pembayaran tidak valid.', null, 400);
}

if ($action === 'create' && $user['role'] === 'customer') {
    $requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);
    $method = $input['method'] ?? '';
    $reference = trim((string)($input['reference'] ?? ''));
    if ($requestId === false || $requestId === null || $requestId < 1 ||
        !in_array($method, ['cash', 'bank_transfer', 'qr'], true) ||
        mb_strlen($reference) > 120) {
        sendResponse('error', 'Pengajuan, metode, atau referensi pembayaran tidak valid.', null, 400);
    }
    $db->beginTransaction();
    try {
        $requestStmt = $db->prepare(
            'SELECT final_amount FROM service_requests
             WHERE id = :id AND customer_id = :customer_id AND status = "completed"
             FOR UPDATE'
        );
        $requestStmt->execute([':id' => $requestId, ':customer_id' => $user['id']]);
        $amount = $requestStmt->fetchColumn();
        if ($amount === false) {
            $db->rollBack();
            sendResponse('error', 'Pembayaran hanya tersedia untuk servis selesai milik Anda.', null, 404);
        }
        $existing = $db->prepare(
            'SELECT status FROM payments WHERE service_request_id = :request_id
             ORDER BY id DESC LIMIT 1'
        );
        $existing->execute([':request_id' => $requestId]);
        if (in_array($existing->fetchColumn(), ['pending', 'paid'], true)) {
            $db->rollBack();
            sendResponse('error', 'Pembayaran sebelumnya masih menunggu verifikasi atau sudah lunas.', null, 409);
        }
        $stmt = $db->prepare(
            'INSERT INTO payments (service_request_id, customer_id, amount, method, reference)
             VALUES (:request_id, :customer_id, :amount, :method, :reference)'
        );
        $stmt->execute([
            ':request_id' => $requestId,
            ':customer_id' => $user['id'],
            ':amount' => $amount,
            ':method' => $method,
            ':reference' => $reference !== '' ? $reference : null,
        ]);
        $paymentId = (int)$db->lastInsertId();
        $db->prepare(
            'INSERT INTO service_request_events (service_request_id, actor_id, event_type, description)
             VALUES (:request_id, :actor_id, "payment_pending", "Pembayaran dicatat dan menunggu verifikasi admin.")'
        )->execute([':request_id' => $requestId, ':actor_id' => $user['id']]);
        notifyUsers($db, staffUserIds($db), $requestId, 'Pembayaran menunggu verifikasi',
            sprintf('Pembayaran servis #%d sebesar Rp%s perlu diverifikasi.',
                $requestId, number_format((float)$amount, 0, ',', '.')), 'payment');
        $db->commit();
        sendResponse('success', 'Pembayaran dicatat dan menunggu verifikasi admin.', [
            'id' => $paymentId,
            'status' => 'pending',
        ], 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix payment create: ' . $exception->getMessage());
        sendResponse('error', 'Pembayaran gagal dicatat.', null, 500);
    }
}

if ($action === 'gateway_create' && $user['role'] === 'customer') {
    $requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);
    $provider = mb_substr(trim((string)($input['provider'] ?? 'qris')), 0, 60);
    if ($requestId === false || $requestId === null || $requestId < 1) {
        sendResponse('error', 'ID pengajuan pembayaran tidak valid.', null, 400);
    }
    $db->beginTransaction();
    try {
        $request = $db->prepare('SELECT final_amount FROM service_requests
                                 WHERE id = :id AND customer_id = :customer_id
                                   AND status = "completed" FOR UPDATE');
        $request->execute([':id' => $requestId, ':customer_id' => $user['id']]);
        $amount = $request->fetchColumn();
        if ($amount === false) {
            $db->rollBack();
            sendResponse('error', 'Payment gateway hanya tersedia untuk servis selesai milik Anda.', null, 404);
        }
        $existing = $db->prepare('SELECT status FROM payments
                                  WHERE service_request_id = :request_id
                                  ORDER BY id DESC LIMIT 1');
        $existing->execute([':request_id' => $requestId]);
        if (in_array($existing->fetchColumn(), ['pending', 'paid'], true)) {
            $db->rollBack();
            sendResponse('error', 'Pembayaran untuk servis ini masih aktif atau sudah lunas.', null, 409);
        }
        $db->prepare('INSERT INTO payments
                      (service_request_id, customer_id, amount, method, status, reference)
                      VALUES (:request_id, :customer_id, :amount, "qr", "pending", :reference)')
           ->execute([
               ':request_id' => $requestId,
               ':customer_id' => $user['id'],
               ':amount' => $amount,
               ':reference' => 'gateway-' . $requestId . '-' . time(),
           ]);
        $paymentId = (int)$db->lastInsertId();
        $gatewayReference = 'SF-' . $paymentId . '-' . bin2hex(random_bytes(8));
        $checkoutUrl = '';
        $midtransServerKey = serfixEnv('SERFIX_MIDTRANS_SERVER_KEY', '');
        $xenditSecretKey = serfixEnv('SERFIX_XENDIT_SECRET_KEY', '');
        if (strtolower($provider) === 'midtrans' && $midtransServerKey !== '') {
            $payload = json_encode([
                'transaction_details' => [
                    'order_id' => $gatewayReference,
                    'gross_amount' => (int)round((float)$amount),
                ],
                'customer_details' => [
                    'first_name' => mb_substr((string)$user['name'], 0, 100),
                    'email' => (string)$user['email'],
                ],
            ]);
            $ch = curl_init(serfixEnv('SERFIX_MIDTRANS_PRODUCTION', 'false') === 'true'
                ? 'https://app.midtrans.com/snap/v1/transactions'
                : 'https://app.sandbox.midtrans.com/snap/v1/transactions');
            curl_setopt_array($ch, [
                CURLOPT_POST => true,
                CURLOPT_POSTFIELDS => $payload,
                CURLOPT_HTTPHEADER => ['Content-Type: application/json', 'Accept: application/json',
                                       'Authorization: Basic ' . base64_encode($midtransServerKey . ':')],
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_TIMEOUT => 20,
            ]);
            $gatewayBody = curl_exec($ch);
            $gatewayStatus = curl_getinfo($ch, CURLINFO_HTTP_CODE);
            curl_close($ch);
            $gatewayData = json_decode((string)$gatewayBody, true);
            if ($gatewayStatus >= 200 && $gatewayStatus < 300 && is_array($gatewayData)) {
                $checkoutUrl = (string)($gatewayData['redirect_url'] ?? '');
            } else {
                throw new RuntimeException('Midtrans tidak mengembalikan checkout URL.');
            }
        } elseif (strtolower($provider) === 'xendit' && $xenditSecretKey !== '') {
            $payload = json_encode([
                'external_id' => $gatewayReference,
                'amount' => (float)$amount,
                'payer_email' => (string)$user['email'],
                'description' => 'Pembayaran servis SerFix',
            ]);
            $ch = curl_init('https://api.xendit.co/v2/invoices');
            curl_setopt_array($ch, [
                CURLOPT_POST => true,
                CURLOPT_POSTFIELDS => $payload,
                CURLOPT_HTTPHEADER => ['Content-Type: application/json', 'Accept: application/json',
                                       'Authorization: Basic ' . base64_encode($xenditSecretKey . ':')],
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_TIMEOUT => 20,
            ]);
            $gatewayBody = curl_exec($ch);
            $gatewayStatus = curl_getinfo($ch, CURLINFO_HTTP_CODE);
            curl_close($ch);
            $gatewayData = json_decode((string)$gatewayBody, true);
            if ($gatewayStatus >= 200 && $gatewayStatus < 300 && is_array($gatewayData)) {
                $checkoutUrl = (string)($gatewayData['invoice_url'] ?? '');
            } else {
                throw new RuntimeException('Xendit tidak mengembalikan invoice URL.');
            }
        }
        $db->prepare('INSERT INTO payment_gateway_transactions
                      (payment_id, provider, gateway_reference, checkout_url, raw_status)
                      VALUES (:payment_id, :provider, :reference, :checkout, "pending")')
           ->execute([
               ':payment_id' => $paymentId,
               ':provider' => $provider,
               ':reference' => $gatewayReference,
               ':checkout' => $checkoutUrl,
           ]);
        $db->commit();
        sendResponse('success', 'Transaksi payment gateway dibuat.', [
            'payment_id' => $paymentId,
            'gateway_reference' => $gatewayReference,
            'provider' => $provider,
            'amount' => (float)$amount,
            'status' => 'pending',
            'checkout_url' => $checkoutUrl,
        ], 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix gateway create: ' . $exception->getMessage());
        sendResponse('error', 'Pembuatan transaksi gateway gagal.', null, 500);
    }
}

if ($action === 'refund' && in_array($user['role'], ['admin', 'manager'], true)) {
    $paymentId = filter_var($input['payment_id'] ?? null, FILTER_VALIDATE_INT);
    $amount = filter_var($input['amount'] ?? null, FILTER_VALIDATE_FLOAT);
    $reference = mb_substr(trim((string)($input['reference'] ?? '')), 0, 160);
    if ($paymentId === false || $paymentId === null || $paymentId < 1 || $amount === false || $amount <= 0) {
        sendResponse('error', 'Pembayaran atau jumlah refund tidak valid.', null, 400);
    }
    $db->beginTransaction();
    try {
        $payment = $db->prepare('SELECT id, amount, status, customer_id, service_request_id
                                 FROM payments WHERE id=:id FOR UPDATE');
        $payment->execute([':id' => $paymentId]);
        $row = $payment->fetch(PDO::FETCH_ASSOC);
        if (!$row || $row['status'] !== 'paid' || $amount > (float)$row['amount']) {
            $db->rollBack();
            sendResponse('error', 'Pembayaran tidak memenuhi syarat refund.', null, 409);
        }
        $db->prepare('INSERT INTO refunds (payment_id,amount,reference,status,processed_by)
                      VALUES (:payment_id,:amount,:reference,"pending",:processor)')
           ->execute([':payment_id' => $paymentId, ':amount' => $amount,
                      ':reference' => $reference, ':processor' => $user['id']]);
        $db->prepare('UPDATE payments SET status="refunded" WHERE id=:id')
           ->execute([':id' => $paymentId]);
        notifyUsers($db, [(int)$row['customer_id']], (int)$row['service_request_id'], 'Refund diproses',
            sprintf('Refund Rp%s sedang diproses.', number_format((float)$amount, 0, ',', '.')), 'payment');
        $db->commit();
        sendResponse('success', 'Refund dicatat untuk diproses.', null, 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        sendResponse('error', 'Refund gagal dicatat.', null, 500);
    }
}

if ($action === 'verify' && in_array($user['role'], ['admin', 'manager'], true)) {
    $paymentId = filter_var($input['payment_id'] ?? null, FILTER_VALIDATE_INT);
    $decision = $input['decision'] ?? '';
    if ($paymentId === false || $paymentId === null || $paymentId < 1 ||
        !in_array($decision, ['paid', 'rejected'], true)) {
        sendResponse('error', 'Pembayaran dan keputusan verifikasi tidak valid.', null, 400);
    }
    $db->beginTransaction();
    try {
        $payment = $db->prepare(
            'SELECT id, service_request_id, customer_id, amount, status FROM payments WHERE id = :id FOR UPDATE'
        );
        $payment->execute([':id' => $paymentId]);
        $row = $payment->fetch(PDO::FETCH_ASSOC);
        if (!$row || $row['status'] !== 'pending') {
            $db->rollBack();
            sendResponse('error', 'Pembayaran tidak ditemukan atau sudah diverifikasi.', null, 409);
        }
        $update = $db->prepare(
            'UPDATE payments SET status = :status, verified_by = :verifier,
             paid_at = IF(:paid_status = "paid", NOW(), NULL) WHERE id = :id'
        );
        $update->execute([
            ':status' => $decision,
            ':verifier' => $user['id'],
            ':paid_status' => $decision,
            ':id' => $paymentId,
        ]);
        if ($decision === 'paid') {
            serfixAwardLoyaltyAndReferral($db, (int)$row['customer_id'], (int)$row['service_request_id'], (float)$row['amount']);
        }
        $db->prepare(
            'INSERT INTO service_request_events (service_request_id, actor_id, event_type, description)
             VALUES (:request_id, :actor_id, :event_type, :description)'
        )->execute([
            ':request_id' => $row['service_request_id'],
            ':actor_id' => $user['id'],
            ':event_type' => 'payment_' . $decision,
            ':description' => $decision === 'paid'
                ? 'Admin memverifikasi pembayaran.'
                : 'Admin menolak pembayaran; pelanggan dapat mengirim ulang bukti.',
        ]);
        notifyUsers($db, [(int)$row['customer_id']], (int)$row['service_request_id'],
            $decision === 'paid' ? 'Pembayaran diterima' : 'Pembayaran ditolak',
            $decision === 'paid'
                ? 'Pembayaran Anda telah diverifikasi. Terima kasih!'
                : 'Pembayaran belum dapat diverifikasi. Silakan kirim ulang bukti pembayaran.',
            'payment');
        $db->commit();
        sendResponse('success', 'Status pembayaran diperbarui.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix payment verification: ' . $exception->getMessage());
        sendResponse('error', 'Verifikasi pembayaran gagal.', null, 500);
    }
}

sendResponse('error', 'Aksi pembayaran tidak diizinkan.', null, 403);
