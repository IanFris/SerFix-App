<?php
// ====================================================================
// SerFix Backend - Notifikasi in-app + push (FCM HTTP v1)
//
// notifyUsers() menyimpan notifikasi di tabel service_notifications
// (boleh di dalam transaksi). Push dikirim SETELAH respons terkirim ke
// klien, dan hanya untuk notifikasi yang benar-benar ter-commit, sehingga
// transaksi yang di-rollback tidak menghasilkan push palsu.
//
// Push aktif bila SERFIX_FCM_SERVICE_ACCOUNT berisi path file JSON service
// account Firebase (simpan di luar folder web).
// ====================================================================

require_once __DIR__ . '/../config/env.php';

/**
 * @param int[] $userIds penerima; duplikat, nilai kosong, dan $excludeUserId diabaikan
 * @param string $type kategori untuk navigasi di aplikasi (request, estimate,
 *        payment, warranty, message, schedule, cancellation, general)
 */
function notifyUsers(PDO $db, array $userIds, ?int $requestId, string $title,
                     string $message, string $type = 'request', ?int $excludeUserId = null): void {
    $recipients = array_unique(array_filter(array_map('intval', $userIds),
        fn (int $id) => $id > 0 && $id !== $excludeUserId));
    if (!$recipients) {
        return;
    }
    $title = mb_substr($title, 0, 160);
    $message = mb_substr($message, 0, 500);
    $type = mb_substr($type, 0, 30);
    $insert = $db->prepare('INSERT INTO service_notifications
                            (user_id, service_request_id, type, title, message)
                            VALUES (:user_id, :request_id, :type, :title, :message)');
    foreach ($recipients as $userId) {
        $insert->execute([
            ':user_id' => $userId,
            ':request_id' => $requestId ?: null,
            ':type' => $type,
            ':title' => $title,
            ':message' => $message,
        ]);
        $GLOBALS['serfix_push_queue'][] = [
            'id' => (int)$db->lastInsertId(),
            'user_id' => $userId,
            'request_id' => $requestId,
            'type' => $type,
            'title' => $title,
            'message' => $message,
        ];
    }
    $GLOBALS['serfix_push_db'] = $db;
    if (empty($GLOBALS['serfix_push_registered'])) {
        $GLOBALS['serfix_push_registered'] = true;
        register_shutdown_function('serfixFlushPushQueue');
    }
}

/** Pelanggan dan teknisi yang terkait dengan sebuah pengajuan. */
function requestParticipantIds(PDO $db, int $requestId): array {
    $stmt = $db->prepare('SELECT customer_id, technician_id FROM service_requests WHERE id = :id');
    $stmt->execute([':id' => $requestId]);
    $row = $stmt->fetch(PDO::FETCH_ASSOC);
    return $row ? ['customer' => (int)$row['customer_id'], 'technician' => (int)$row['technician_id']] :
        ['customer' => 0, 'technician' => 0];
}

/** Semua admin/manajer, untuk notifikasi yang perlu ditindaklanjuti staf. */
function staffUserIds(PDO $db, array $roles = ['admin', 'manager']): array {
    $placeholders = implode(',', array_fill(0, count($roles), '?'));
    $stmt = $db->prepare("SELECT id FROM users WHERE role IN ($placeholders)");
    $stmt->execute(array_values($roles));
    return array_map('intval', $stmt->fetchAll(PDO::FETCH_COLUMN));
}

function serfixFlushPushQueue(): void {
    $queue = $GLOBALS['serfix_push_queue'] ?? [];
    $GLOBALS['serfix_push_queue'] = [];
    $db = $GLOBALS['serfix_push_db'] ?? null;
    if (!$queue || !$db instanceof PDO) {
        return;
    }
    $serviceAccount = serfixLoadServiceAccount();
    if ($serviceAccount === null) {
        return;
    }
    // Lepaskan klien lebih dulu agar pengiriman push tidak memperlambat respons.
    ignore_user_abort(true);
    if (function_exists('fastcgi_finish_request')) {
        fastcgi_finish_request();
    }
    try {
        if ($db->inTransaction()) {
            return; // transaksi tidak di-commit: notifikasi akan hilang, jangan kirim push.
        }
        $ids = array_column($queue, 'id');
        $placeholders = implode(',', array_fill(0, count($ids), '?'));
        $committed = $db->prepare("SELECT id FROM service_notifications WHERE id IN ($placeholders)");
        $committed->execute($ids);
        $existing = array_flip(array_map('intval', $committed->fetchAll(PDO::FETCH_COLUMN)));

        $accessToken = serfixFcmAccessToken($serviceAccount);
        if ($accessToken === null) {
            return;
        }
        $tokens = $db->prepare('SELECT token FROM push_devices WHERE user_id = :user_id');
        $remove = $db->prepare('DELETE FROM push_devices WHERE token = :token');
        foreach ($queue as $item) {
            if (!isset($existing[$item['id']])) {
                continue;
            }
            $tokens->execute([':user_id' => $item['user_id']]);
            foreach ($tokens->fetchAll(PDO::FETCH_COLUMN) as $token) {
                if (serfixSendFcm($serviceAccount['project_id'], $accessToken, (string)$token, $item) === 'invalid_token') {
                    $remove->execute([':token' => $token]);
                }
            }
        }
    } catch (Throwable $exception) {
        error_log('SerFix push: ' . $exception->getMessage());
    }
}

function serfixLoadServiceAccount(): ?array {
    $path = (string)serfixEnv('SERFIX_FCM_SERVICE_ACCOUNT', '');
    if ($path === '' || !is_readable($path)) {
        return null;
    }
    $data = json_decode((string)file_get_contents($path), true);
    if (!is_array($data) || empty($data['client_email']) || empty($data['private_key']) ||
        empty($data['project_id'])) {
        error_log('SerFix push: file service account FCM tidak valid.');
        return null;
    }
    return $data;
}

function serfixBase64Url(string $value): string {
    return rtrim(strtr(base64_encode($value), '+/', '-_'), '=');
}

/** OAuth2 access token untuk FCM, di-cache di folder temp sampai hampir kedaluwarsa. */
function serfixFcmAccessToken(array $serviceAccount): ?string {
    $cacheFile = sys_get_temp_dir() . '/serfix_fcm_' . md5($serviceAccount['client_email']) . '.json';
    $cached = is_readable($cacheFile) ? json_decode((string)file_get_contents($cacheFile), true) : null;
    if (is_array($cached) && ($cached['expires_at'] ?? 0) > time() + 60) {
        return (string)$cached['access_token'];
    }

    $tokenUri = (string)($serviceAccount['token_uri'] ?? 'https://oauth2.googleapis.com/token');
    $now = time();
    $unsigned = serfixBase64Url(json_encode(['alg' => 'RS256', 'typ' => 'JWT'])) . '.' .
        serfixBase64Url(json_encode([
            'iss' => $serviceAccount['client_email'],
            'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
            'aud' => $tokenUri,
            'iat' => $now,
            'exp' => $now + 3600,
        ]));
    if (!openssl_sign($unsigned, $signature, $serviceAccount['private_key'], OPENSSL_ALGO_SHA256)) {
        error_log('SerFix push: gagal menandatangani JWT service account.');
        return null;
    }
    $ch = curl_init($tokenUri);
    curl_setopt_array($ch, [
        CURLOPT_POST => true,
        CURLOPT_POSTFIELDS => http_build_query([
            'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
            'assertion' => $unsigned . '.' . serfixBase64Url($signature),
        ]),
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 10,
    ]);
    $body = json_decode((string)curl_exec($ch), true);
    $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    if ($status !== 200 || !is_array($body) || empty($body['access_token'])) {
        error_log('SerFix push: gagal mengambil access token FCM (HTTP ' . $status . ').');
        return null;
    }
    $expiresAt = $now + (int)($body['expires_in'] ?? 3600);
    @file_put_contents($cacheFile, json_encode([
        'access_token' => $body['access_token'],
        'expires_at' => $expiresAt,
    ]), LOCK_EX);
    @chmod($cacheFile, 0600);
    return (string)$body['access_token'];
}

/** @return string 'sent' | 'invalid_token' | 'failed' */
function serfixSendFcm(string $projectId, string $accessToken, string $deviceToken, array $item): string {
    $payload = [
        'message' => [
            'token' => $deviceToken,
            'notification' => ['title' => $item['title'], 'body' => $item['message']],
            'data' => [
                'notification_id' => (string)$item['id'],
                'service_request_id' => (string)($item['request_id'] ?? ''),
                'type' => (string)$item['type'],
            ],
            'android' => [
                'priority' => 'HIGH',
                'notification' => ['channel_id' => 'serfix_updates'],
            ],
            'apns' => ['payload' => ['aps' => ['sound' => 'default']]],
        ],
    ];
    $ch = curl_init('https://fcm.googleapis.com/v1/projects/' . rawurlencode($projectId) . '/messages:send');
    curl_setopt_array($ch, [
        CURLOPT_POST => true,
        CURLOPT_HTTPHEADER => [
            'Authorization: Bearer ' . $accessToken,
            'Content-Type: application/json',
        ],
        CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE),
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 8,
    ]);
    $body = (string)curl_exec($ch);
    $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    if ($status >= 200 && $status < 300) {
        return 'sent';
    }
    // Token tidak terdaftar lagi (app di-uninstall / token diganti) → hapus.
    if ($status === 404 || str_contains($body, 'UNREGISTERED') ||
        ($status === 400 && str_contains($body, 'registration token'))) {
        return 'invalid_token';
    }
    error_log('SerFix push: FCM HTTP ' . $status . ' ' . mb_substr($body, 0, 300));
    return 'failed';
}
