<?php
// ====================================================================
// SerFix Backend - CORS & Standard Response Helper
// ====================================================================

require_once __DIR__ . '/../config/env.php';

/**
 * CORS hanya untuk origin yang diizinkan. Aplikasi mobile/desktop tidak
 * mengirim header Origin sehingga tidak terpengaruh; pembatasan ini berlaku
 * untuk browser (Flutter web atau dashboard pihak ketiga).
 */
function serfixOriginAllowed(string $origin): bool {
    $configured = trim((string)serfixEnv('SERFIX_ALLOWED_ORIGINS', ''));
    if ($configured !== '') {
        $allowed = array_filter(array_map(
            fn ($item) => rtrim(trim($item), '/'),
            explode(',', $configured)
        ));
        return in_array(rtrim($origin, '/'), $allowed, true);
    }
    // Tanpa konfigurasi: hanya localhost (port bebas) saat development.
    return !serfixIsProduction() &&
        preg_match('#^https?://(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$#i', $origin) === 1;
}

$requestOrigin = $_SERVER['HTTP_ORIGIN'] ?? '';
if (is_string($requestOrigin) && $requestOrigin !== '' && serfixOriginAllowed($requestOrigin)) {
    header("Access-Control-Allow-Origin: " . $requestOrigin);
    header("Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS");
    header("Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With");
    header("Access-Control-Max-Age: 600");
}
header("Vary: Origin");
header("Content-Type: application/json; charset=UTF-8");
header("X-Content-Type-Options: nosniff");

// Handle preflight OPTIONS request
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

/**
 * Format response JSON standar:
 * { "status": "success" | "error", "message": "...", "data": ... }
 */
function sendResponse(string $status, string $message, $data = null, int $httpCode = 200): void {
    http_response_code($httpCode);
    $body = (string)json_encode([
        "status"  => $status,
        "message" => $message,
        "data"    => $data
    ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    // Bila ada push yang akan dikirim setelah respons (lihat notifications.php),
    // tutup koneksi lebih dulu agar aplikasi tidak menunggu FCM.
    $closeEarly = !empty($GLOBALS['serfix_push_queue']) && !ini_get('zlib.output_compression');
    if ($closeEarly) {
        header('Content-Length: ' . strlen($body));
        header('Connection: close');
    }
    echo $body;
    if ($closeEarly) {
        while (ob_get_level() > 0) {
            ob_end_flush();
        }
        flush();
    }
    exit;
}

/**
 * Membaca data request dari JSON body atau $_POST (multipart form data)
 */
function getRequestData(): array {
    $contentType = $_SERVER["CONTENT_TYPE"] ?? '';
    if (stripos($contentType, 'application/json') !== false) {
        $raw = file_get_contents("php://input");
        $json = json_decode($raw, true);
        return is_array($json) ? $json : [];
    }
    return $_POST;
}

set_exception_handler(function (Throwable $exception): void {
    error_log($exception->getMessage());
    http_response_code(500);
    echo json_encode([
        "status" => "error",
        "message" => "Server SerFix sedang bermasalah. Coba lagi beberapa menit lagi.",
        "data" => null
    ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
});
?>
