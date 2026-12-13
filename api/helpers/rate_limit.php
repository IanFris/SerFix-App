<?php
// ====================================================================
// SerFix Backend - Rate limiter berbasis database (sliding window)
// Memerlukan tabel api_rate_limits (migrasi 006).
// ====================================================================

/**
 * Menolak request dengan HTTP 429 bila `$bucket` sudah mencapai `$maxHits`
 * dalam `$windowSeconds` terakhir. Setiap panggilan dihitung sebagai satu hit.
 * Bila tabel belum ada (migrasi belum diimpor) limiter dilewati dan dicatat.
 */
function enforceRateLimit(PDO $db, string $bucket, int $maxHits, int $windowSeconds,
                          string $message = 'Terlalu banyak percobaan. Coba lagi beberapa menit lagi.'): void {
    $key = hash('sha256', $bucket);
    try {
        if (random_int(1, 50) === 1) {
            $db->exec('DELETE FROM api_rate_limits WHERE created_at < DATE_SUB(NOW(), INTERVAL 1 DAY)');
        }
        $count = $db->prepare('SELECT COUNT(*) FROM api_rate_limits
                               WHERE bucket_key = :bucket
                                 AND created_at >= DATE_SUB(NOW(), INTERVAL :window SECOND)');
        $count->execute([':bucket' => $key, ':window' => $windowSeconds]);
        if ((int)$count->fetchColumn() >= $maxHits) {
            header('Retry-After: ' . $windowSeconds);
            sendResponse('error', $message, null, 429);
        }
        $db->prepare('INSERT INTO api_rate_limits (bucket_key) VALUES (:bucket)')
           ->execute([':bucket' => $key]);
    } catch (PDOException $exception) {
        error_log('SerFix rate limit dilewati: ' . $exception->getMessage());
    }
}

function clientIp(): string {
    return (string)($_SERVER['REMOTE_ADDR'] ?? 'unknown');
}
