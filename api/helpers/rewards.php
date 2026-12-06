<?php
declare(strict_types=1);

/**
 * Validasi kode voucher dan hitung potongan harga.
 * Mengembalikan array ['voucher' => row, 'discount' => float] atau null bila tidak valid.
 */
function serfixValidateVoucher(PDO $db, string $rawCode, float $amount, ?string &$error = null): ?array
{
    $code = strtoupper(preg_replace('/[^A-Za-z0-9-]/', '', trim($rawCode)) ?? '');
    if ($code === '') {
        $error = 'Kode voucher wajib diisi.';
        return null;
    }
    $stmt = $db->prepare(
        'SELECT * FROM promo_vouchers
         WHERE code = :code AND is_active = 1
         LIMIT 1'
    );
    $stmt->execute([':code' => $code]);
    $voucher = $stmt->fetch(PDO::FETCH_ASSOC);
    if (!$voucher) {
        $error = 'Kode voucher tidak ditemukan atau tidak aktif.';
        return null;
    }
    $now = new DateTimeImmutable();
    if (!empty($voucher['starts_at']) && new DateTimeImmutable((string)$voucher['starts_at']) > $now) {
        $error = 'Voucher belum memasuki masa berlaku.';
        return null;
    }
    if (!empty($voucher['expires_at']) && new DateTimeImmutable((string)$voucher['expires_at']) < $now) {
        $error = 'Voucher sudah kedaluwarsa.';
        return null;
    }
    if ($voucher['usage_limit'] !== null && (int)$voucher['used_count'] >= (int)$voucher['usage_limit']) {
        $error = 'Kuota pemakaian voucher sudah habis.';
        return null;
    }
    $minAmount = (float)$voucher['minimum_amount'];
    if ($amount < $minAmount) {
        $error = sprintf(
            'Minimal transaksi untuk voucher ini adalah Rp%s.',
            number_format($minAmount, 0, ',', '.')
        );
        return null;
    }
    $value = (float)$voucher['discount_value'];
    $discount = $voucher['discount_type'] === 'percent'
        ? round($amount * min(100.0, $value) / 100.0, 2)
        : $value;
    $discount = max(0.0, min($amount, $discount));

    return [
        'voucher' => $voucher,
        'discount' => $discount,
    ];
}

/**
 * Tambah poin loyalty setelah pembayaran lunas dan cairkan bonus referral bila ada.
 */
function serfixAwardLoyaltyAndReferral(PDO $db, int $customerId, int $requestId, float $paidAmount): void
{
    if ($customerId < 1 || $paidAmount <= 0) {
        return;
    }
    $points = max(1, (int)floor($paidAmount / 10000));
    $db->prepare(
        'INSERT INTO loyalty_accounts (customer_id, points, lifetime_points)
         VALUES (:id, :points, :lifetime)
         ON DUPLICATE KEY UPDATE
           points = points + :delta_points,
           lifetime_points = lifetime_points + :delta_lifetime'
    )->execute([
        ':id' => $customerId,
        ':points' => $points,
        ':lifetime' => $points,
        ':delta_points' => $points,
        ':delta_lifetime' => $points,
    ]);
    $db->prepare(
        'INSERT INTO loyalty_transactions (customer_id, points, reason, service_request_id)
         VALUES (:id, :points, :reason, :request_id)'
    )->execute([
        ':id' => $customerId,
        ':points' => $points,
        ':reason' => sprintf('Pembayaran servis #%d', $requestId),
        ':request_id' => $requestId,
    ]);

    // Cairkan bonus referral bila pelanggan baru menyelesaikan pembayaran pertamanya.
    $ref = $db->prepare(
        'SELECT ru.id, rc.customer_id AS referrer_id, rc.reward_points
         FROM referral_usages ru
         JOIN referral_codes rc ON rc.id = ru.referral_code_id
         WHERE ru.new_customer_id = :customer_id AND ru.status = "pending"
         LIMIT 1 FOR UPDATE'
    );
    $ref->execute([':customer_id' => $customerId]);
    $refRow = $ref->fetch(PDO::FETCH_ASSOC);
    if ($refRow) {
        $reward = max(10, (int)$refRow['reward_points']);
        $referrerId = (int)$refRow['referrer_id'];
        $db->prepare('UPDATE referral_usages SET status = "rewarded" WHERE id = :id')
           ->execute([':id' => (int)$refRow['id']]);
        $db->prepare(
            'INSERT INTO loyalty_accounts (customer_id, points, lifetime_points)
             VALUES (:id, :points, :lifetime)
             ON DUPLICATE KEY UPDATE
               points = points + :delta_points,
               lifetime_points = lifetime_points + :delta_lifetime'
        )->execute([
            ':id' => $referrerId,
            ':points' => $reward,
            ':lifetime' => $reward,
            ':delta_points' => $reward,
            ':delta_lifetime' => $reward,
        ]);
        $db->prepare(
            'INSERT INTO loyalty_transactions (customer_id, points, reason, service_request_id)
             VALUES (:id, :points, :reason, :request_id)'
        )->execute([
            ':id' => $referrerId,
            ':points' => $reward,
            ':reason' => 'Bonus referral pelanggan baru',
            ':request_id' => $requestId,
        ]);
    }
}
