<?php
declare(strict_types=1);

// ====================================================================
// SerFix - Callback / webhook payment gateway
// Format yang didukung (selalu diverifikasi; gagal = ditolak):
//  1. Midtrans notification: order_id, status_code, gross_amount,
//     transaction_status, signature_key = SHA512(order_id + status_code +
//     gross_amount + SERFIX_MIDTRANS_SERVER_KEY)
//  2. Xendit invoice callback: external_id, status; header
//     x-callback-token = SERFIX_XENDIT_CALLBACK_TOKEN
//  3. Generik: {"gateway_reference": "...", "status": "..."}; header
//     X-SerFix-Signature = HMAC-SHA256(raw body, SERFIX_PAYMENT_WEBHOOK_SECRET)
// ====================================================================

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/format.php';
require_once __DIR__ . '/../helpers/notifications.php';
require_once __DIR__ . '/../helpers/rewards.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Callback payment gateway menggunakan POST.', null, 405);
}

function callbackHeader(string $name): string {
    $key = 'HTTP_' . strtoupper(str_replace('-', '_', $name));
    return trim((string)($_SERVER[$key] ?? ''));
}

$rawBody = (string)file_get_contents('php://input');
$input = json_decode($rawBody, true);
if (!is_array($input)) {
    $input = $_POST;
}

$gatewayReference = '';
$rawStatus = '';
$verified = false;

if (isset($input['order_id'], $input['signature_key'])) {
    // --- Midtrans ---
    $serverKey = (string)serfixEnv('SERFIX_MIDTRANS_SERVER_KEY', '');
    $gatewayReference = trim((string)$input['order_id']);
    $rawStatus = strtolower(trim((string)($input['transaction_status'] ?? '')));
    if ($serverKey !== '') {
        $expected = hash('sha512', $gatewayReference . (string)($input['status_code'] ?? '') .
            (string)($input['gross_amount'] ?? '') . $serverKey);
        $verified = hash_equals($expected, (string)$input['signature_key']);
    }
    // Kartu kredit dengan fraud_status "challenge" belum dianggap lunas.
    if ($rawStatus === 'capture' && strtolower((string)($input['fraud_status'] ?? 'accept')) !== 'accept') {
        $rawStatus = 'pending';
    }
} elseif (isset($input['external_id']) && callbackHeader('x-callback-token') !== '') {
    // --- Xendit ---
    $callbackToken = (string)serfixEnv('SERFIX_XENDIT_CALLBACK_TOKEN', '');
    $gatewayReference = trim((string)$input['external_id']);
    $rawStatus = strtolower(trim((string)($input['status'] ?? '')));
    $verified = $callbackToken !== '' && hash_equals($callbackToken, callbackHeader('x-callback-token'));
} else {
    // --- Generik (HMAC raw body) ---
    $secret = (string)serfixEnv('SERFIX_PAYMENT_WEBHOOK_SECRET', '');
    $gatewayReference = trim((string)($input['gateway_reference'] ?? ''));
    $rawStatus = strtolower(trim((string)($input['status'] ?? '')));
    $signature = strtolower(callbackHeader('X-SerFix-Signature'));
    if ($secret !== '') {
        $verified = $signature !== '' && hash_equals(hash_hmac('sha256', $rawBody, $secret), $signature);
    } else {
        $verified = !serfixIsProduction() &&
            serfixEnv('SERFIX_ALLOW_UNSIGNED_CALLBACKS', 'false') === 'true';
    }
}

if (!$verified) {
    error_log('SerFix gateway callback ditolak: signature/token tidak valid untuk ' . $gatewayReference);
    sendResponse('error', 'Signature callback tidak valid.', null, 401);
}
if ($gatewayReference === '') {
    sendResponse('error', 'Referensi gateway wajib diisi.', null, 400);
}

$status = in_array($rawStatus, ['paid', 'settled', 'settlement', 'success', 'capture'], true)
    ? 'paid'
    : (in_array($rawStatus, ['expired', 'expire', 'failed', 'rejected', 'denied', 'deny', 'cancel'], true)
        ? 'rejected'
        : 'pending');

$db = (new Database())->getConnection();
$db->beginTransaction();
try {
    $txn = $db->prepare('SELECT payment_id FROM payment_gateway_transactions
                         WHERE gateway_reference = :reference FOR UPDATE');
    $txn->execute([':reference' => $gatewayReference]);
    $paymentId = $txn->fetchColumn();
    if ($paymentId === false) {
        $db->rollBack();
        sendResponse('error', 'Transaksi gateway tidak ditemukan.', null, 404);
    }
    $db->prepare('UPDATE payment_gateway_transactions SET raw_status = :raw_status
                  WHERE gateway_reference = :reference')
       ->execute([':raw_status' => mb_substr($rawStatus ?: 'pending', 0, 40),
                  ':reference' => $gatewayReference]);
    if ($status !== 'pending') {
        // Hanya pembayaran yang masih pending yang boleh berubah, sehingga
        // callback berulang/terlambat tidak membatalkan pembayaran yang lunas.
        $update = $db->prepare('UPDATE payments SET status = :status,
                                paid_at = IF(:paid_status = "paid", NOW(), NULL)
                                WHERE id = :payment_id AND status = "pending"');
        $update->execute([
            ':status' => $status,
            ':paid_status' => $status,
            ':payment_id' => (int)$paymentId,
        ]);
        if ($update->rowCount() > 0) {
            $payment = $db->prepare('SELECT service_request_id, customer_id, amount
                                     FROM payments WHERE id = :payment_id');
            $payment->execute([':payment_id' => (int)$paymentId]);
            $paymentRow = $payment->fetch(PDO::FETCH_ASSOC);
            if ($paymentRow) {
                if ($status === 'paid') {
                    serfixAwardLoyaltyAndReferral(
                        $db,
                        (int)$paymentRow['customer_id'],
                        (int)$paymentRow['service_request_id'],
                        (float)$paymentRow['amount']
                    );
                }
                $amountText = formatRupiah((float)$paymentRow['amount']);
                notifyUsers($db, [(int)$paymentRow['customer_id']], (int)$paymentRow['service_request_id'],
                    $status === 'paid' ? 'Pembayaran diterima' : 'Pembayaran belum berhasil',
                    $status === 'paid'
                        ? sprintf('%s untuk pesanan #%d sudah kami terima. Terima kasih.', $amountText,
                            (int)$paymentRow['service_request_id'])
                        : sprintf('%s untuk pesanan #%d belum masuk. Buka pesanannya untuk membayar lagi.',
                            $amountText, (int)$paymentRow['service_request_id']),
                    'payment');
            }
        }
    }
    $db->commit();
    sendResponse('success', 'Callback payment gateway diproses.', ['status' => $status]);
} catch (Throwable $exception) {
    if ($db->inTransaction()) $db->rollBack();
    error_log('SerFix gateway callback: ' . $exception->getMessage());
    sendResponse('error', 'Callback payment gateway gagal diproses.', null, 500);
}
