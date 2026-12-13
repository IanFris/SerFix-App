<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';
require_once __DIR__ . '/../helpers/format.php';
require_once __DIR__ . '/../helpers/rate_limit.php';
require_once __DIR__ . '/../helpers/notifications.php';
require_once __DIR__ . '/../helpers/rewards.php';

$db = (new Database())->getConnection();
$user = requireUserRole($db, ['customer', 'admin', 'manager']);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $requestId = filter_input(INPUT_GET, 'request_id', FILTER_VALIDATE_INT);
    if ($requestId === false) {
        sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 400);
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
        'Terlalu banyak percobaan pembayaran. Coba lagi 10 menit lagi.');
}
if (!is_string($action)) {
    sendResponse('error', 'Aksi tidak dikenal.', null, 400);
}

if ($action === 'create' && $user['role'] === 'customer') {
    $requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);
    $method = $input['method'] ?? '';
    $reference = trim((string)($input['reference'] ?? ''));
    $problem = match (true) {
        !$requestId || $requestId < 1 => 'Pesanan ini tidak ditemukan.',
        !in_array($method, ['cash', 'bank_transfer', 'qr'], true) => 'Pilih dulu cara bayarnya.',
        mb_strlen($reference) > 120 => 'Nomor referensi maksimal 120 karakter.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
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
            sendResponse('error', 'Pembayaran bisa dilakukan setelah servisnya selesai.', null, 404);
        }
        $existing = $db->prepare(
            'SELECT status FROM payments WHERE service_request_id = :request_id
             ORDER BY id DESC LIMIT 1'
        );
        $existing->execute([':request_id' => $requestId]);
        if (in_array($existing->fetchColumn(), ['pending', 'paid'], true)) {
            $db->rollBack();
            sendResponse('error', 'Pembayaran pesanan ini sedang dicek admin atau sudah lunas.', null, 409);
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
        $methodText = match ($method) {
            'cash' => 'tunai',
            'bank_transfer' => 'lewat transfer bank',
            default => 'lewat pembayaran online',
        };
        $db->prepare(
            'INSERT INTO service_request_events (service_request_id, actor_id, event_type, description)
             VALUES (:request_id, :actor_id, "payment_pending", :description)'
        )->execute([
            ':request_id' => $requestId,
            ':actor_id' => $user['id'],
            ':description' => sprintf('Pelanggan membayar %s %s. Menunggu dicek admin.',
                formatRupiah((float)$amount), $methodText),
        ]);
        notifyUsers($db, staffUserIds($db), $requestId, 'Pembayaran perlu dicek',
            sprintf('%s %s untuk pesanan #%d.', formatRupiah((float)$amount), $methodText, $requestId),
            'payment');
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
        sendResponse('error', 'Pembayaran Anda belum tercatat. Coba lagi.', null, 500);
    }
}

if ($action === 'gateway_create' && $user['role'] === 'customer') {
    $requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);
    $provider = mb_substr(trim((string)($input['provider'] ?? 'qris')), 0, 60);
    if ($requestId === false || $requestId === null || $requestId < 1) {
        sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 400);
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
            sendResponse('error', 'Pembayaran bisa dilakukan setelah servisnya selesai.', null, 404);
        }
        $existing = $db->prepare('SELECT status FROM payments
                                  WHERE service_request_id = :request_id
                                  ORDER BY id DESC LIMIT 1');
        $existing->execute([':request_id' => $requestId]);
        if (in_array($existing->fetchColumn(), ['pending', 'paid'], true)) {
            $db->rollBack();
            sendResponse('error', 'Pembayaran pesanan ini sedang dicek admin atau sudah lunas.', null, 409);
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
        // Kode yang dipegang pelanggan harus sama dengan yang dilihat admin
        // di daftar pembayaran.
        $db->prepare('UPDATE payments SET reference = :reference WHERE id = :id')
           ->execute([':reference' => $gatewayReference, ':id' => $paymentId]);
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
        sendResponse('error', 'Pembayaran online sedang bermasalah. Coba lagi, atau pilih cara bayar lain.', null, 500);
    }
}

if ($action === 'refund' && in_array($user['role'], ['admin', 'manager'], true)) {
    $paymentId = filter_var($input['payment_id'] ?? null, FILTER_VALIDATE_INT);
    $amount = filter_var($input['amount'] ?? null, FILTER_VALIDATE_FLOAT);
    $reference = mb_substr(trim((string)($input['reference'] ?? '')), 0, 160);
    if ($paymentId === false || $paymentId === null || $paymentId < 1 || $amount === false || $amount <= 0) {
        sendResponse('error', 'Isi jumlah dana yang dikembalikan, lebih dari Rp 0.', null, 400);
    }
    $db->beginTransaction();
    try {
        $payment = $db->prepare('SELECT id, amount, status, customer_id, service_request_id
                                 FROM payments WHERE id=:id FOR UPDATE');
        $payment->execute([':id' => $paymentId]);
        $row = $payment->fetch(PDO::FETCH_ASSOC);
        if (!$row || $row['status'] !== 'paid' || $amount > (float)$row['amount']) {
            $db->rollBack();
            sendResponse('error', 'Dana hanya bisa dikembalikan untuk pembayaran yang lunas, paling banyak sebesar yang dibayar.', null, 409);
        }
        $db->prepare('INSERT INTO refunds (payment_id,amount,reference,status,processed_by)
                      VALUES (:payment_id,:amount,:reference,"pending",:processor)')
           ->execute([':payment_id' => $paymentId, ':amount' => $amount,
                      ':reference' => $reference, ':processor' => $user['id']]);
        $db->prepare('UPDATE payments SET status="refunded" WHERE id=:id')
           ->execute([':id' => $paymentId]);
        notifyUsers($db, [(int)$row['customer_id']], (int)$row['service_request_id'], 'Dana Anda akan dikembalikan',
            sprintf('%s untuk pesanan #%d sedang kami siapkan.', formatRupiah((float)$amount),
                (int)$row['service_request_id']), 'payment');
        $db->commit();
        sendResponse('success', 'Refund dicatat untuk diproses.', null, 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix refund create: ' . $exception->getMessage());
        sendResponse('error', 'Pengembalian dana belum tercatat. Coba lagi.', null, 500);
    }
}

if ($action === 'verify' && in_array($user['role'], ['admin', 'manager'], true)) {
    $paymentId = filter_var($input['payment_id'] ?? null, FILTER_VALIDATE_INT);
    $decision = $input['decision'] ?? '';
    if ($paymentId === false || $paymentId === null || $paymentId < 1 ||
        !in_array($decision, ['paid', 'rejected'], true)) {
        sendResponse('error', 'Pilih terima atau tolak untuk pembayaran ini.', null, 400);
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
            sendResponse('error', 'Pembayaran ini sudah diputuskan. Muat ulang daftarnya.', null, 409);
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
                ? 'Pembayaran diterima. Pesanan ini lunas.'
                : 'Pembayaran ditolak. Pelanggan bisa membayar lagi.',
        ]);
        $amountText = formatRupiah((float)$row['amount']);
        notifyUsers($db, [(int)$row['customer_id']], (int)$row['service_request_id'],
            $decision === 'paid' ? 'Pembayaran diterima' : 'Pembayaran belum bisa diterima',
            $decision === 'paid'
                ? sprintf('%s untuk pesanan #%d sudah kami terima. Terima kasih.', $amountText,
                    (int)$row['service_request_id'])
                : sprintf('%s untuk pesanan #%d belum cocok dengan catatan kami. Cek lagi, lalu kirim ulang dari halaman pesanan.',
                    $amountText, (int)$row['service_request_id']),
            'payment');
        $db->commit();
        sendResponse('success', 'Status pembayaran diperbarui.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('SerFix payment verification: ' . $exception->getMessage());
        sendResponse('error', 'Keputusan pembayaran belum tersimpan. Coba lagi.', null, 500);
    }
}

sendResponse('error', 'Akun Anda tidak punya izin untuk ini.', null, 403);
