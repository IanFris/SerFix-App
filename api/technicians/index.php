<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    sendResponse('error', 'Gunakan metode GET.', null, 405);
}

$db = (new Database())->getConnection();
$viewer = requireUserRole($db, ['customer', 'technician', 'admin', 'manager']);
$action = (string)($_GET['action'] ?? '');

// --------------------------------------------------------------------
// Ketersediaan per slot untuk form pemesanan (tanpa identitas teknisi).
// --------------------------------------------------------------------
if ($action === 'availability') {
    $area = trim((string)($_GET['area'] ?? ''));
    $categoryId = filter_input(INPUT_GET, 'category_id', FILTER_VALIDATE_INT);
    $date = (string)($_GET['date'] ?? '');
    $parsedDate = DateTimeImmutable::createFromFormat('!Y-m-d', $date);
    if ($area === '' || !$categoryId || $parsedDate === false) {
        sendResponse('error', 'Pilih dulu layanan, area, dan harinya.', null, 400);
    }
    $category = $db->prepare('SELECT default_duration_minutes FROM service_categories WHERE id = :id');
    $category->execute([':id' => $categoryId]);
    $duration = (int)($category->fetchColumn() ?: 120);
    $hours = $db->prepare('SELECT opening_time, closing_time FROM service_areas
                           WHERE LOWER(TRIM(name)) = LOWER(TRIM(:area)) AND is_active = 1 LIMIT 1');
    $hours->execute([':area' => $area]);
    $areaHours = $hours->fetch(PDO::FETCH_ASSOC) ?: ['opening_time' => '08:00:00', 'closing_time' => '17:00:00'];
    $open = $parsedDate->setTime(...array_map('intval', array_slice(explode(':', $areaHours['opening_time']), 0, 2)));
    $close = $parsedDate->setTime(...array_map('intval', array_slice(explode(':', $areaHours['closing_time']), 0, 2)));

    $count = $db->prepare('SELECT COUNT(DISTINCT tp.user_id)
        FROM technician_profiles tp
        JOIN users u ON u.id = tp.user_id AND u.role = "technician"
        JOIN technician_skills ts ON ts.technician_id = tp.user_id AND ts.category_id = :category_id
        WHERE tp.is_available = 1
          AND LOWER(TRIM(tp.service_area)) = LOWER(TRIM(:area))
          AND NOT EXISTS (
            SELECT 1 FROM service_requests sr
            WHERE sr.technician_id = tp.user_id
              AND sr.status IN ("assigned", "in_progress", "waiting_approval")
              AND sr.requested_at < TIMESTAMPADD(MINUTE, :duration, :slot_start)
              AND TIMESTAMPADD(MINUTE, sr.duration_minutes, sr.requested_at) > :slot_start2)');
    $slots = [];
    for ($slot = $open; $slot->modify("+{$duration} minutes") <= $close; $slot = $slot->modify('+60 minutes')) {
        $start = $slot->format('Y-m-d H:i:s');
        $count->execute([':category_id' => $categoryId, ':area' => $area, ':duration' => $duration,
                         ':slot_start' => $start, ':slot_start2' => $start]);
        $slots[] = ['time' => $slot->format('H:i'), 'available' => (int)$count->fetchColumn()];
    }
    sendResponse('success', 'Ketersediaan teknisi berhasil diambil.', $slots);
}

// --------------------------------------------------------------------
// Profil kepercayaan teknisi (rating, ulasan, pekerjaan selesai).
// Pelanggan hanya dapat melihat teknisi yang ditugaskan ke pesanannya.
// Nomor telepon tidak pernah dikirim ke pelanggan.
// --------------------------------------------------------------------
if ($action === 'profile') {
    $technicianId = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);
    if (!$technicianId) {
        sendResponse('error', 'Profil teknisi ini tidak ditemukan.', null, 400);
    }
    if ($viewer['role'] === 'customer') {
        $access = $db->prepare('SELECT 1 FROM service_requests
                                WHERE technician_id = :technician_id AND customer_id = :customer_id LIMIT 1');
        $access->execute([':technician_id' => $technicianId, ':customer_id' => $viewer['id']]);
        if ($access->fetchColumn() === false) {
            sendResponse('error', 'Profil teknisi ini tidak ditemukan.', null, 404);
        }
    }
    $profile = $db->prepare('SELECT u.id, u.name, u.created_at AS joined_at, tp.service_area,
               GROUP_CONCAT(DISTINCT sc.name ORDER BY sc.name SEPARATOR ", ") AS skills
        FROM users u JOIN technician_profiles tp ON tp.user_id = u.id
        LEFT JOIN technician_skills ts ON ts.technician_id = u.id
        LEFT JOIN service_categories sc ON sc.id = ts.category_id
        WHERE u.id = :id AND u.role = "technician"
        GROUP BY u.id, u.name, u.created_at, tp.service_area');
    $profile->execute([':id' => $technicianId]);
    $row = $profile->fetch(PDO::FETCH_ASSOC);
    if (!$row) {
        sendResponse('error', 'Profil teknisi ini tidak ditemukan.', null, 404);
    }
    $jobs = $db->prepare('SELECT COUNT(*) FROM service_requests
                          WHERE technician_id = :id AND status = "completed"');
    $jobs->execute([':id' => $technicianId]);
    $rating = $db->prepare('SELECT COUNT(*) AS total, AVG(rating) AS average
                            FROM service_reviews WHERE technician_id = :id');
    $rating->execute([':id' => $technicianId]);
    $ratingRow = $rating->fetch(PDO::FETCH_ASSOC);
    $reviews = $db->prepare('SELECT r.rating, r.review, r.created_at, c.name AS customer_name
                             FROM service_reviews r JOIN users c ON c.id = r.customer_id
                             WHERE r.technician_id = :id ORDER BY r.created_at DESC LIMIT 3');
    $reviews->execute([':id' => $technicianId]);
    $recent = array_map(fn (array $review) => [
        'rating' => (int)$review['rating'],
        'review' => $review['review'],
        'created_at' => $review['created_at'],
        // Hanya nama depan pelanggan yang ditampilkan.
        'customer_first_name' => explode(' ', trim((string)$review['customer_name']))[0] ?: 'Pelanggan',
    ], $reviews->fetchAll(PDO::FETCH_ASSOC));
    sendResponse('success', 'Profil teknisi berhasil diambil.', [
        'id' => (int)$row['id'],
        'name' => $row['name'],
        'service_area' => $row['service_area'],
        'skills' => $row['skills'] ?? '',
        'joined_at' => $row['joined_at'],
        'completed_jobs' => (int)$jobs->fetchColumn(),
        'review_count' => (int)$ratingRow['total'],
        'rating_average' => $ratingRow['average'] === null ? null : round((float)$ratingRow['average'], 1),
        'recent_reviews' => $recent,
    ]);
}

// Daftar lengkap (termasuk telepon) hanya untuk admin/manajer.
if (!in_array($viewer['role'], ['admin', 'manager'], true)) {
    sendResponse('error', 'Daftar teknisi hanya untuk admin dan manajer.', null, 403);
}
$area = trim((string)($_GET['area'] ?? ''));
$categoryId = filter_input(INPUT_GET, 'category_id', FILTER_VALIDATE_INT);
$requestedAt = trim((string)($_GET['requested_at'] ?? ''));
$duration = filter_input(INPUT_GET, 'duration_minutes', FILTER_VALIDATE_INT);
$sql = 'SELECT u.id, u.name, tp.service_area, tp.phone, tp.is_available,
               GROUP_CONCAT(DISTINCT sc.name ORDER BY sc.name SEPARATOR ", ") AS skills,
               GROUP_CONCAT(DISTINCT ts.category_id ORDER BY ts.category_id) AS skill_ids
        FROM technician_profiles tp
        JOIN users u ON u.id = tp.user_id
        LEFT JOIN technician_skills ts ON ts.technician_id = tp.user_id
        LEFT JOIN service_categories sc ON sc.id = ts.category_id AND sc.is_active = 1
        WHERE u.role = "technician"';
$params = [];
if ($area !== '') {
    $sql .= ' AND LOWER(TRIM(tp.service_area)) = LOWER(TRIM(:area))';
    $params[':area'] = $area;
}
if ($categoryId !== false && $categoryId !== null) {
    $sql .= ' AND EXISTS (
        SELECT 1 FROM technician_skills skill
        WHERE skill.technician_id = tp.user_id AND skill.category_id = :category_id
    )';
    $params[':category_id'] = $categoryId;
}
if ($requestedAt !== '') {
    try {
        $requestedAt = (new DateTimeImmutable($requestedAt))->format('Y-m-d H:i:s');
    } catch (Throwable) {
        sendResponse('error', 'Pilih dulu jadwalnya.', null, 400);
    }
    if ($duration === false || $duration === null || $duration < 1 || $duration > 1440) {
        sendResponse('error', 'Lama pengerjaannya harus 1 sampai 1440 menit.', null, 400);
    }
    $sql .= ' AND NOT EXISTS (
        SELECT 1 FROM service_requests sr
        WHERE sr.technician_id = tp.user_id
          AND sr.status IN ("assigned", "in_progress", "waiting_approval")
          AND sr.requested_at < TIMESTAMPADD(MINUTE, :duration, :requested_at)
          AND TIMESTAMPADD(MINUTE, sr.duration_minutes, sr.requested_at) > :slot_start
    )';
    $params[':duration'] = $duration;
    $params[':requested_at'] = $requestedAt;
    $params[':slot_start'] = $requestedAt;
}
$sql .= ' GROUP BY u.id, u.name, tp.service_area, tp.phone, tp.is_available ORDER BY u.name';
$stmt = $db->prepare($sql);
$stmt->execute($params);
sendResponse('success', 'Daftar teknisi berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
