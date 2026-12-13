<?php
declare(strict_types=1);

// ====================================================================
// SerFix Backend - Cara menulis uang dan waktu di pesan untuk pengguna
// (notifikasi, riwayat pesanan, pesan error). Bentuknya sama dengan yang
// tampil di aplikasi.
// ====================================================================

/** "Rp 150.000", dengan spasi yang tidak bisa dipatah di ujung baris. */
function formatRupiah(float $amount): string
{
    return "Rp\u{00A0}" . number_format($amount, 0, ',', '.');
}

/** "14 Des 2026" */
function formatDay(string $value): string
{
    $months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
               'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    $at = new DateTimeImmutable($value);
    return $at->format('j') . ' ' . $months[(int)$at->format('n') - 1] . ' ' . $at->format('Y');
}

/** "14 Des 2026, 09.00" */
function formatSchedule(string $value): string
{
    return formatDay($value) . ', ' . (new DateTimeImmutable($value))->format('H.i');
}
