<?php
declare(strict_types=1);

require_once __DIR__ . '/../helpers/response.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../helpers/auth.php';
require_once __DIR__ . '/../helpers/format.php';
require_once __DIR__ . '/../helpers/notifications.php';
require_once __DIR__ . '/../helpers/rewards.php';

$db = (new Database())->getConnection();
$user = requireUserRole($db, ['customer', 'technician', 'admin', 'manager']);

function canAccessRequest(PDO $db, array $user, int $requestId): bool
{
    $stmt = $db->prepare('SELECT customer_id, technician_id FROM service_requests WHERE id = :id');
    $stmt->execute([':id' => $requestId]);
    $request = $stmt->fetch(PDO::FETCH_ASSOC);
    if (!$request) return false;
    return in_array($user['role'], ['admin', 'manager'], true)
        || (int)$request['customer_id'] === (int)$user['id']
        || (int)$request['technician_id'] === (int)$user['id'];
}

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $action = trim((string)($_GET['action'] ?? ''));
    if ($action === 'notifications') {
        $stmt = $db->prepare('SELECT id, service_request_id, type, title, message, is_read, created_at
                              FROM service_notifications WHERE user_id = :user_id
                              ORDER BY created_at DESC, id DESC LIMIT 100');
        $stmt->execute([':user_id' => $user['id']]);
        sendResponse('success', 'Notifikasi berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'sync') {
        // Endpoint ringan untuk polling: klien hanya memuat ulang data bila
        // `version` atau `latest_notification_id` berubah.
        $notif = $db->prepare('SELECT COALESCE(SUM(is_read = 0), 0) AS unread, COALESCE(MAX(id), 0) AS latest
                               FROM service_notifications WHERE user_id = :user_id');
        $notif->execute([':user_id' => $user['id']]);
        $notifRow = $notif->fetch(PDO::FETCH_ASSOC);

        $scope = match ($user['role']) {
            'customer' => 'sr.customer_id = :scope_user',
            'technician' => 'sr.technician_id = :scope_user',
            default => '1 = 1',
        };
        $scopeParams = $scope === '1 = 1' ? [] : [':scope_user' => $user['id']];
        $requests = $db->prepare("SELECT COUNT(*) AS total, COALESCE(MAX(sr.updated_at), '') AS changed
                                  FROM service_requests sr WHERE $scope");
        $requests->execute($scopeParams);
        $events = $db->prepare("SELECT COALESCE(MAX(e.id), 0) FROM service_request_events e
                                JOIN service_requests sr ON sr.id = e.service_request_id WHERE $scope");
        $events->execute($scopeParams);
        // Perjalanan teknisi tidak mengubah service_requests.updated_at,
        // jadi ikut dihitung agar status "Dalam Perjalanan" segera tampil.
        $tracking = $db->prepare("SELECT COALESCE(MAX(t.updated_at), '') FROM service_tracking t
                                  JOIN service_requests sr ON sr.id = t.service_request_id WHERE $scope");
        $tracking->execute($scopeParams);
        $parts = [$requests->fetch(PDO::FETCH_ASSOC), (int)$events->fetchColumn(),
                  (string)$tracking->fetchColumn()];
        if ($user['role'] === 'customer') {
            $payments = $db->prepare('SELECT COUNT(*), COALESCE(MAX(id), 0), COALESCE(SUM(status = "paid"), 0)
                                      FROM payments WHERE customer_id = :customer_id');
            $payments->execute([':customer_id' => $user['id']]);
            $parts[] = $payments->fetch(PDO::FETCH_NUM);
        } elseif (in_array($user['role'], ['admin', 'manager'], true)) {
            $parts[] = $db->query('SELECT COUNT(*), COALESCE(MAX(id), 0), COALESCE(SUM(status = "pending"), 0)
                                   FROM payments')->fetch(PDO::FETCH_NUM);
            $parts[] = $db->query('SELECT COUNT(*), COALESCE(SUM(status = "pending"), 0)
                                   FROM warranty_claims')->fetch(PDO::FETCH_NUM);
        }
        sendResponse('success', 'Status sinkronisasi berhasil diambil.', [
            'unread_count' => (int)$notifRow['unread'],
            'latest_notification_id' => (int)$notifRow['latest'],
            'version' => sha1(json_encode($parts)),
            'server_time' => date('c'),
        ]);
    }
    if ($action === 'assets') {
        if ($user['role'] !== 'customer') {
            sendResponse('error', 'Daftar perangkat hanya ada di akun pelanggan.', null, 403);
        }
        $stmt = $db->prepare('SELECT a.*, c.name AS category_name
                              FROM customer_assets a
                              LEFT JOIN service_categories c ON c.id = a.category_id
                              WHERE a.customer_id = :customer_id
                              ORDER BY COALESCE(a.next_service_at, "9999-12-31") ASC, a.name');
        $stmt->execute([':customer_id' => $user['id']]);
        sendResponse('success', 'Aset pelanggan berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'profile') {
        $stmt = $db->prepare('SELECT id, name, email, phone, emergency_phone,
                                     two_factor_enabled, role, created_at
                              FROM users WHERE id = :id');
        $stmt->execute([':id' => $user['id']]);
        sendResponse('success', 'Profil berhasil diambil.', $stmt->fetch(PDO::FETCH_ASSOC) ?: null);
    }
    if ($action === 'addresses') {
        if ($user['role'] !== 'customer') sendResponse('error', 'Alamat tersimpan hanya ada di akun pelanggan.', null, 403);
        $stmt = $db->prepare('SELECT * FROM customer_addresses
                              WHERE customer_id = :customer_id
                              ORDER BY is_default DESC, id DESC');
        $stmt->execute([':customer_id' => $user['id']]);
        sendResponse('success', 'Alamat berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'vouchers') {
        $sql = 'SELECT id, code, name, description, discount_type, discount_value,
                       minimum_amount, usage_limit, used_count, starts_at, expires_at
                FROM promo_vouchers WHERE is_active = 1';
        $params = [];
        if ($user['role'] !== 'admin' && $user['role'] !== 'manager') {
            // Voucher LOYAL-... hasil tukar poin adalah milik satu pelanggan;
            // kodenya hanya tampil ke pelanggan yang menukarnya.
            $sql .= ' AND (starts_at IS NULL OR starts_at <= NOW())
                      AND (expires_at IS NULL OR expires_at >= NOW())
                      AND (usage_limit IS NULL OR used_count < usage_limit)
                      AND (code NOT LIKE "LOYAL-%" OR EXISTS (
                        SELECT 1 FROM loyalty_transactions lt
                        WHERE lt.customer_id = :customer_id
                          AND lt.reason LIKE CONCAT("%", promo_vouchers.code)
                      ))';
            $params[':customer_id'] = $user['id'];
        }
        $sql .= ' ORDER BY expires_at IS NULL, expires_at ASC';
        $stmt = $db->prepare($sql);
        $stmt->execute($params);
        sendResponse('success', 'Voucher berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'validate_voucher') {
        $code = trim((string)($_GET['code'] ?? ''));
        $amount = max(0.0, (float)($_GET['amount'] ?? 0));
        $error = null;
        $validated = serfixValidateVoucher($db, $code, $amount, $error);
        if ($validated === null) {
            sendResponse('error', $error ?? 'Voucher ini tidak bisa dipakai.', null, 400);
        }
        $v = $validated['voucher'];
        sendResponse('success', 'Voucher valid.', [
            'id' => (int)$v['id'],
            'code' => $v['code'],
            'name' => $v['name'],
            'discount_type' => $v['discount_type'],
            'discount_value' => (float)$v['discount_value'],
            'discount_amount' => $validated['discount'],
            'final_estimate' => max(0.0, $amount - $validated['discount']),
        ]);
    }
    if ($action === 'asset_history') {
        if ($user['role'] !== 'customer') sendResponse('error', 'Riwayat perangkat hanya ada di akun pelanggan.', null, 403);
        $assetId = filter_input(INPUT_GET, 'asset_id', FILTER_VALIDATE_INT);
        if ($assetId === false || $assetId === null || $assetId < 1) {
            sendResponse('error', 'Perangkat ini sudah tidak ada di daftar Anda.', null, 400);
        }
        $owner = $db->prepare('SELECT id FROM customer_assets WHERE id = :id AND customer_id = :customer_id');
        $owner->execute([':id' => $assetId, ':customer_id' => $user['id']]);
        if ($owner->fetchColumn() === false) {
            sendResponse('error', 'Perangkat ini sudah tidak ada di daftar Anda.', null, 404);
        }
        $stmt = $db->prepare('SELECT * FROM asset_service_history
                              WHERE asset_id = :asset_id
                              ORDER BY performed_at DESC, id DESC');
        $stmt->execute([':asset_id' => $assetId]);
        sendResponse('success', 'Riwayat servis aset berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'loyalty') {
        if ($user['role'] !== 'customer') sendResponse('error', 'Poin hanya ada di akun pelanggan.', null, 403);
        $account = $db->prepare('SELECT points, lifetime_points, updated_at FROM loyalty_accounts WHERE customer_id = :id');
        $account->execute([':id' => $user['id']]);
        $row = $account->fetch(PDO::FETCH_ASSOC) ?: ['points' => 0, 'lifetime_points' => 0, 'updated_at' => null];
        $tx = $db->prepare('SELECT id, points, reason, service_request_id, created_at
                            FROM loyalty_transactions WHERE customer_id = :id
                            ORDER BY created_at DESC LIMIT 100');
        $tx->execute([':id' => $user['id']]);
        $row['transactions'] = $tx->fetchAll(PDO::FETCH_ASSOC);
        sendResponse('success', 'Saldo loyalty berhasil diambil.', $row);
    }
    if ($action === 'referral') {
        if ($user['role'] !== 'customer') sendResponse('error', 'Kode ajak teman hanya ada di akun pelanggan.', null, 403);
        $codeStmt = $db->prepare('SELECT * FROM referral_codes WHERE customer_id=:id');
        $codeStmt->execute([':id' => $user['id']]);
        $codeRow = $codeStmt->fetch(PDO::FETCH_ASSOC);
        if (!$codeRow) {
            $code = 'SF-' . strtoupper(substr(bin2hex(random_bytes(4)), 0, 8));
            $db->prepare('INSERT INTO referral_codes (customer_id,code) VALUES (:id,:code)')
               ->execute([':id' => $user['id'], ':code' => $code]);
            $codeStmt->execute([':id' => $user['id']]);
            $codeRow = $codeStmt->fetch(PDO::FETCH_ASSOC);
        }
        $usage = $db->prepare('SELECT ru.status, ru.created_at, u.name AS new_customer_name
                               FROM referral_usages ru
                               JOIN referral_codes rc ON rc.id=ru.referral_code_id
                               JOIN users u ON u.id=ru.new_customer_id
                               WHERE rc.customer_id=:id ORDER BY ru.created_at DESC');
        $usage->execute([':id' => $user['id']]);
        $codeRow['usages'] = $usage->fetchAll(PDO::FETCH_ASSOC);
        sendResponse('success', 'Kode referral berhasil diambil.', $codeRow);
    }
    if ($action === 'subscriptions') {
        if ($user['role'] !== 'customer') sendResponse('error', 'Jadwal perawatan rutin hanya ada di akun pelanggan.', null, 403);
        $stmt = $db->prepare('SELECT ms.*, ca.name AS asset_name
                              FROM maintenance_subscriptions ms
                              LEFT JOIN customer_assets ca ON ca.id = ms.asset_id
                              WHERE ms.customer_id = :id ORDER BY ms.next_service_at ASC');
        $stmt->execute([':id' => $user['id']]);
        sendResponse('success', 'Langganan perawatan berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'cancellations') {
        $sql = 'SELECT cr.*, sr.device_name, sr.requested_at, u.name AS customer_name
                FROM cancellation_requests cr
                JOIN service_requests sr ON sr.id = cr.service_request_id
                JOIN users u ON u.id = cr.customer_id';
        $params = [];
        if ($user['role'] === 'customer') {
            $sql .= ' WHERE cr.customer_id = :id';
            $params[':id'] = $user['id'];
        } elseif (!in_array($user['role'], ['admin', 'manager'], true)) {
            sendResponse('error', 'Permintaan batal hanya bisa dilihat pelanggan, admin, dan manajer.', null, 403);
        }
        $sql .= ' ORDER BY cr.created_at DESC';
        $stmt = $db->prepare($sql);
        $stmt->execute($params);
        sendResponse('success', 'Permintaan pembatalan berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'refunds') {
        if (!in_array($user['role'], ['admin', 'manager'], true)) {
            sendResponse('error', 'Pengembalian dana hanya bisa dilihat admin dan manajer.', null, 403);
        }
        // Dana dari pesanan yang dibatalkan bisa belum punya pembayaran;
        // pelanggan dan pesanannya diambil dari permintaan batalnya.
        $stmt = $db->query('SELECT r.*,
                                   COALESCE(p.service_request_id, cr.service_request_id) AS service_request_id,
                                   COALESCE(p.customer_id, cr.customer_id) AS customer_id,
                                   u.name AS customer_name
                            FROM refunds r
                            LEFT JOIN payments p ON p.id = r.payment_id
                            LEFT JOIN cancellation_requests cr ON cr.id = r.cancellation_id
                            LEFT JOIN users u ON u.id = COALESCE(p.customer_id, cr.customer_id)
                            ORDER BY r.created_at DESC LIMIT 100');
        sendResponse('success', 'Daftar refund berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'routes') {
        if (!in_array($user['role'], ['technician', 'admin', 'manager'], true)) sendResponse('error', 'Rute kunjungan hanya untuk teknisi, admin, dan manajer.', null, 403);
        $date = trim((string)($_GET['date'] ?? date('Y-m-d')));
        $techId = $user['role'] === 'technician' ? (int)$user['id'] : (int)($_GET['technician_id'] ?? 0);
        $stmt = $db->prepare('SELECT * FROM technician_routes WHERE technician_id = :tech AND route_date = :date');
        $stmt->execute([':tech' => $techId ?: (int)$user['id'], ':date' => $date]);
        sendResponse('success', 'Rute teknisi berhasil diambil.', $stmt->fetch(PDO::FETCH_ASSOC) ?: null);
    }
    if ($action === 'attendance') {
        if (!in_array($user['role'], ['technician', 'admin', 'manager'], true)) sendResponse('error', 'Absen hanya untuk teknisi, admin, dan manajer.', null, 403);
        $sql = 'SELECT ta.*, u.name FROM technician_attendance ta JOIN users u ON u.id = ta.technician_id';
        $params = [];
        if ($user['role'] === 'technician') {
            $sql .= ' WHERE ta.technician_id = :id';
            $params[':id'] = $user['id'];
        }
        $sql .= ' ORDER BY ta.created_at DESC LIMIT 100';
        $stmt = $db->prepare($sql);
        $stmt->execute($params);
        sendResponse('success', 'Riwayat absensi berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'shifts') {
        if ($user['role'] === 'customer') sendResponse('error', 'Jadwal shift hanya untuk teknisi, admin, dan manajer.', null, 403);
        $stmt = $db->prepare('SELECT tsa.*, ts.name, ts.starts_at, ts.ends_at,
                                     u.name AS technician_name
                              FROM technician_shift_assignments tsa
                              JOIN technician_shifts ts ON ts.id = tsa.shift_id
                              JOIN users u ON u.id = tsa.technician_id
                              ORDER BY tsa.work_date DESC');
        $stmt->execute();
        sendResponse('success', 'Shift teknisi berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'audit') {
        if (!in_array($user['role'], ['admin', 'manager'], true)) sendResponse('error', 'Catatan aktivitas hanya untuk admin dan manajer.', null, 403);
        $stmt = $db->query('SELECT al.*, u.name AS actor_name FROM audit_logs al
                            LEFT JOIN users u ON u.id = al.actor_id
                            ORDER BY al.created_at DESC LIMIT 200');
        sendResponse('success', 'Audit log berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'backups') {
        if ($user['role'] !== 'admin') sendResponse('error', 'Cadangan hanya bisa dikelola admin.', null, 403);
        $stmt = $db->query('SELECT * FROM backup_jobs ORDER BY created_at DESC LIMIT 50');
        sendResponse('success', 'Riwayat backup berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'reports') {
        if (!in_array($user['role'], ['admin', 'manager'], true)) sendResponse('error', 'Laporan hanya untuk admin dan manajer.', null, 403);
        $format = strtolower(trim((string)($_GET['format'] ?? 'json')));
        $from = trim((string)($_GET['from'] ?? date('Y-m-01')));
        $to = trim((string)($_GET['to'] ?? date('Y-m-t')));
        $stmt = $db->prepare('SELECT sr.id, sr.requested_at, sr.status, sr.estimate_approved_at,
                                     sr.estimate_amount, sr.final_amount, sc.name AS service_name,
                                     customer.name AS customer_name, technician.name AS technician_name
                              FROM service_requests sr
                              JOIN service_categories sc ON sc.id=sr.category_id
                              JOIN users customer ON customer.id=sr.customer_id
                              LEFT JOIN users technician ON technician.id=sr.technician_id
                              WHERE sr.requested_at BETWEEN :from AND :to
                              ORDER BY sr.requested_at DESC');
        $stmt->execute([':from' => $from . ' 00:00:00', ':to' => $to . ' 23:59:59']);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
        if ($format === 'csv') {
            $csv = "Nomor pesanan,Jadwal,Status,Layanan,Pelanggan,Teknisi,Perkiraan biaya,Biaya akhir\n";
            foreach ($rows as $row) {
                // Istilah statusnya sama dengan yang tampil di aplikasi.
                $status = match (true) {
                    $row['status'] === 'cancelled' => 'Dibatalkan',
                    $row['status'] === 'completed' => 'Selesai',
                    $row['status'] === 'in_progress' => 'Sedang dikerjakan',
                    $row['status'] === 'requested' => 'Menunggu konfirmasi',
                    $row['estimate_approved_at'] === null => 'Perlu persetujuan biaya',
                    default => 'Teknisi ditugaskan',
                };
                $csv .= implode(',', array_map(function($value) {
                    return '"' . str_replace('"', '""', (string)$value) . '"';
                }, [
                    $row['id'], $row['requested_at'], $status, $row['service_name'],
                    $row['customer_name'], $row['technician_name'] ?? '',
                    round((float)$row['estimate_amount']),
                    $row['final_amount'] === null ? '' : round((float)$row['final_amount']),
                ])) . "\n";
            }
            sendResponse('success', 'Laporan CSV berhasil dibuat.', [
                'format' => 'csv',
                'content_base64' => base64_encode($csv),
                'filename' => 'laporan-serfix-' . $from . '-sampai-' . $to . '.csv',
            ]);
        }
        sendResponse('success', 'Laporan berhasil diambil.', $rows);
    }
    if ($action === 'technician_report') {
        if (!in_array($user['role'], ['admin', 'manager'], true)) {
            sendResponse('error', 'Laporan teknisi hanya untuk admin dan manajer.', null, 403);
        }
        // Satu ulasan per pesanan; digabung lewat pesanannya supaya jumlah
        // ulasan tidak melipatgandakan pendapatan.
        $stmt = $db->query('SELECT u.id, u.name,
                                   COUNT(DISTINCT sr.id) AS completed_jobs,
                                   COALESCE(AVG(r.rating), 0) AS average_rating,
                                   COALESCE(SUM(sr.final_amount), 0) AS revenue
                            FROM users u
                            LEFT JOIN service_requests sr ON sr.technician_id = u.id AND sr.status = "completed"
                            LEFT JOIN service_reviews r ON r.service_request_id = sr.id
                            WHERE u.role = "technician"
                            GROUP BY u.id, u.name
                            ORDER BY revenue DESC');
        sendResponse('success', 'Laporan teknisi berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    // Semua aksi di bawah ini terikat pada satu pesanan.
    $requestId = filter_input(INPUT_GET, 'request_id', FILTER_VALIDATE_INT);
    if ($requestId === false || $requestId === null || !canAccessRequest($db, $user, (int)$requestId)) {
        sendResponse('error', 'Pesanan ini tidak ditemukan, atau bukan milik Anda.', null, 404);
    }
    if ($action === 'messages') {
        $stmt = $db->prepare('SELECT m.id, m.sender_id, u.name AS sender_name, m.message, m.created_at
                              FROM service_messages m JOIN users u ON u.id = m.sender_id
                              WHERE m.service_request_id = :request_id ORDER BY m.created_at ASC, m.id ASC');
        $stmt->execute([':request_id' => $requestId]);
        sendResponse('success', 'Percakapan berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'tracking') {
        $stmt = $db->prepare('SELECT status, latitude, longitude, eta_minutes, note, updated_at
                              FROM service_tracking WHERE service_request_id = :request_id');
        $stmt->execute([':request_id' => $requestId]);
        sendResponse('success', 'Status lokasi berhasil diambil.', $stmt->fetch(PDO::FETCH_ASSOC) ?: [
            'status' => 'not_started', 'latitude' => null, 'longitude' => null,
            'eta_minutes' => null, 'note' => 'Teknisi belum berangkat.',
        ]);
    }
    if ($action === 'attachments') {
        $stmt = $db->prepare('SELECT a.id, a.kind, a.file_name, a.file_path, a.created_at, u.name AS uploader_name
                              FROM service_attachments a JOIN users u ON u.id = a.uploaded_by
                              WHERE a.service_request_id = :request_id ORDER BY a.created_at DESC');
        $stmt->execute([':request_id' => $requestId]);
        sendResponse('success', 'Lampiran berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'review') {
        $stmt = $db->prepare('SELECT rating, review, created_at FROM service_reviews
                              WHERE service_request_id = :request_id');
        $stmt->execute([':request_id' => $requestId]);
        sendResponse('success', 'Ulasan berhasil diambil.', $stmt->fetch(PDO::FETCH_ASSOC) ?: null);
    }
    if ($action === 'reschedules') {
        $stmt = $db->prepare('SELECT rp.*, sr.customer_id, sr.technician_id, u.name AS proposer_name
                              FROM reschedule_proposals rp
                              JOIN service_requests sr ON sr.id = rp.service_request_id
                              JOIN users u ON u.id = rp.proposed_by
                              WHERE rp.service_request_id = :request_id
                              ORDER BY rp.created_at DESC');
        $stmt->execute([':request_id' => $requestId]);
        sendResponse('success', 'Usulan jadwal berhasil diambil.', $stmt->fetchAll(PDO::FETCH_ASSOC));
    }
    if ($action === 'invoice') {
        $stmt = $db->prepare('SELECT sr.id, sr.device_name, sr.service_address, sr.requested_at,
                                     sr.estimate_amount, sr.final_amount, sr.status,
                                     customer.name AS customer_name, customer.email AS customer_email,
                                     sc.name AS service_name
                              FROM service_requests sr
                              JOIN users customer ON customer.id = sr.customer_id
                              JOIN service_categories sc ON sc.id = sr.category_id
                              WHERE sr.id = :request_id');
        $stmt->execute([':request_id' => $requestId]);
        $invoice = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$invoice || $invoice['status'] !== 'completed') {
            sendResponse('error', 'Nota bisa dibuka setelah servisnya selesai.', null, 409);
        }
        $parts = $db->prepare('SELECT p.name, wop.quantity, wop.unit_price
                               FROM work_orders wo
                               JOIN work_order_parts wop ON wop.work_order_id = wo.id
                               JOIN parts p ON p.id = wop.part_id
                               WHERE wo.service_request_id = :request_id');
        $parts->execute([':request_id' => $requestId]);
        $invoice['parts'] = $parts->fetchAll(PDO::FETCH_ASSOC);
        sendResponse('success', 'Data invoice berhasil diambil.', $invoice);
    }
    sendResponse('error', 'Aksi tidak dikenal.', null, 400);
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    sendResponse('error', 'Gunakan metode GET atau POST.', null, 405);
}
$input = getRequestData();
$action = $input['action'] ?? '';
$requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);

if (!is_string($action)) sendResponse('error', 'Aksi tidak dikenal.', null, 400);

if ($action === 'read_notifications') {
    $notificationId = filter_var($input['id'] ?? null, FILTER_VALIDATE_INT);
    if ($notificationId) {
        $db->prepare('UPDATE service_notifications SET is_read = 1 WHERE user_id = :user_id AND id = :id')
           ->execute([':user_id' => $user['id'], ':id' => $notificationId]);
        sendResponse('success', 'Notifikasi telah dibaca.', null);
    }
    $db->prepare('UPDATE service_notifications SET is_read = 1 WHERE user_id = :user_id AND is_read = 0')
       ->execute([':user_id' => $user['id']]);
    sendResponse('success', 'Semua notifikasi telah dibaca.', null);
}
if ($action === 'profile') {
    $name = mb_substr(trim((string)($input['name'] ?? '')), 0, 100);
    $phone = mb_substr(trim((string)($input['phone'] ?? '')), 0, 30);
    $emergency = mb_substr(trim((string)($input['emergency_phone'] ?? '')), 0, 30);
    if ($name === '') sendResponse('error', 'Isi dulu nama Anda.', null, 400);
    $db->prepare('UPDATE users SET name = :name, phone = :phone,
                  emergency_phone = :emergency_phone WHERE id = :id')
       ->execute([':name' => $name, ':phone' => $phone ?: null,
                  ':emergency_phone' => $emergency ?: null, ':id' => $user['id']]);
    sendResponse('success', 'Profil berhasil diperbarui.', null);
}
if ($action === 'delete_account') {
    $password = (string)($input['password'] ?? '');
    if ($password === '') {
        sendResponse('error', 'Ketik password Anda untuk menghapus akun.', null, 400);
    }
    $db->beginTransaction();
    try {
        $userRow = $db->prepare('SELECT password_hash FROM users WHERE id = :id FOR UPDATE');
        $userRow->execute([':id' => $user['id']]);
        $hash = (string)$userRow->fetchColumn();
        if ($hash === '' || !password_verify($password, $hash)) {
            $db->rollBack();
            sendResponse('error', 'Password salah. Akun Anda belum dihapus.', null, 403);
        }
        $open = $db->prepare(
            'SELECT COUNT(*) FROM service_requests
             WHERE (customer_id = :cid OR technician_id = :tid)
               AND status IN ("requested","assigned","in_progress","waiting_approval")'
        );
        $open->execute([':cid' => $user['id'], ':tid' => $user['id']]);
        if ((int)$open->fetchColumn() > 0) {
            $db->rollBack();
            sendResponse('error', 'Masih ada pesanan yang berjalan. Selesaikan atau batalkan dulu, baru akun bisa dihapus.', null, 409);
        }
        $anonEmail = 'deleted_' . $user['id'] . '_' . bin2hex(random_bytes(4)) . '@deleted.local';
        $db->prepare(
            'UPDATE users SET name = "Akun Dihapus", email = :email, phone = NULL,
                              emergency_phone = NULL, password_hash = :hash,
                              two_factor_enabled = 0, two_factor_secret = NULL
             WHERE id = :id'
        )->execute([
            ':email' => $anonEmail,
            ':hash' => password_hash(bin2hex(random_bytes(24)), PASSWORD_DEFAULT),
            ':id' => $user['id'],
        ]);
        $db->prepare('DELETE FROM user_sessions WHERE user_id = :id')->execute([':id' => $user['id']]);
        $db->prepare('DELETE FROM push_devices WHERE user_id = :id')->execute([':id' => $user['id']]);
        $db->commit();
        sendResponse('success', 'Akun telah dinonaktifkan dan sesi dihapus.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix delete account: ' . $exception->getMessage());
        sendResponse('error', 'Akun Anda belum terhapus. Coba lagi.', null, 500);
    }
}
if ($action === 'two_factor') {
    $enabled = (bool)($input['enabled'] ?? false);
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    $random = random_bytes(20);
    $binary = unpack('H*', $random)[1];
    $bits = '';
    foreach (str_split($binary) as $hex) $bits .= str_pad(base_convert($hex, 16, 2), 4, '0', STR_PAD_LEFT);
    $secret = '';
    foreach (str_split($bits, 5) as $chunk) {
        if (strlen($chunk) < 5) $chunk = str_pad($chunk, 5, '0');
        $secret .= $alphabet[bindec($chunk)];
    }
    $db->prepare('UPDATE users SET two_factor_enabled = :enabled,
                  two_factor_secret = :secret WHERE id = :id')
       ->execute([':enabled' => $enabled ? 1 : 0, ':secret' => $secret, ':id' => $user['id']]);
    sendResponse('success', $enabled ? 'Two-factor authentication diaktifkan.' : 'Two-factor authentication dinonaktifkan.',
                  $enabled ? ['setup_secret' => $secret] : null);
}
if ($action === 'address') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Alamat hanya bisa disimpan di akun pelanggan.', null, 403);
    $label = mb_substr(trim((string)($input['label'] ?? 'Rumah')), 0, 60);
    $recipient = mb_substr(trim((string)($input['recipient_name'] ?? $user['name'])), 0, 100);
    $phone = mb_substr(trim((string)($input['phone'] ?? '')), 0, 30);
    $address = mb_substr(trim((string)($input['address'] ?? '')), 0, 500);
    $area = mb_substr(trim((string)($input['area'] ?? '')), 0, 120);
    $addressId = filter_var($input['address_id'] ?? null, FILTER_VALIDATE_INT);
    if ($address === '' || $recipient === '') sendResponse('error', 'Isi dulu nama penerima dan alamatnya.', null, 400);
    $isDefault = !empty($input['is_default']);
    if ($isDefault) {
        $db->prepare('UPDATE customer_addresses SET is_default = 0 WHERE customer_id = :id')
           ->execute([':id' => $user['id']]);
    }
    $lat = filter_var($input['latitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $lng = filter_var($input['longitude'] ?? null, FILTER_VALIDATE_FLOAT);
    if ($addressId !== false && $addressId !== null) {
        $db->prepare('UPDATE customer_addresses SET label=:label, recipient_name=:recipient,
                      phone=:phone, address=:address, area=:area, latitude=:lat, longitude=:lng,
                      is_default=:is_default
                      WHERE id=:id AND customer_id=:customer_id')
           ->execute([':label' => $label, ':recipient' => $recipient, ':phone' => $phone,
                      ':address' => $address, ':area' => $area,
                      ':lat' => $lat === false ? null : $lat, ':lng' => $lng === false ? null : $lng,
                      ':is_default' => $isDefault ? 1 : 0, ':id' => $addressId, ':customer_id' => $user['id']]);
    } else {
        $db->prepare('INSERT INTO customer_addresses
                      (customer_id,label,recipient_name,phone,address,area,latitude,longitude,is_default)
                      VALUES (:customer_id,:label,:recipient,:phone,:address,:area,:lat,:lng,:is_default)')
           ->execute([':customer_id' => $user['id'], ':label' => $label, ':recipient' => $recipient,
                      ':phone' => $phone, ':address' => $address, ':area' => $area,
                      ':lat' => $lat === false ? null : $lat, ':lng' => $lng === false ? null : $lng,
                      ':is_default' => $isDefault ? 1 : 0]);
    }
    sendResponse('success', 'Alamat berhasil disimpan.', null, 201);
}
if ($action === 'delete_address') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Alamat hanya ada di akun pelanggan.', null, 403);
    $addressId = filter_var($input['address_id'] ?? null, FILTER_VALIDATE_INT);
    if ($addressId === false || $addressId === null || $addressId < 1) {
        sendResponse('error', 'Alamat ini sudah tidak ada di daftar Anda.', null, 400);
    }
    $stmt = $db->prepare('DELETE FROM customer_addresses WHERE id = :id AND customer_id = :customer_id');
    $stmt->execute([':id' => $addressId, ':customer_id' => $user['id']]);
    if (!$stmt->rowCount()) {
        sendResponse('error', 'Alamat ini sudah tidak ada di daftar Anda.', null, 404);
    }
    sendResponse('success', 'Alamat berhasil dihapus.', null);
}
if ($action === 'voucher') {
    if (!in_array($user['role'], ['admin', 'manager'], true)) sendResponse('error', 'Voucher hanya bisa dikelola admin dan manajer.', null, 403);
    $code = strtoupper(preg_replace('/[^A-Za-z0-9-]/', '', (string)($input['code'] ?? '')));
    $name = mb_substr(trim((string)($input['name'] ?? '')), 0, 160);
    $discountType = (string)($input['discount_type'] ?? 'fixed');
    $discountValue = filter_var($input['discount_value'] ?? null, FILTER_VALIDATE_FLOAT);
    $problem = match (true) {
        $code === '' => 'Tulis dulu kode vouchernya, boleh huruf, angka, dan tanda hubung.',
        $name === '' => 'Tulis dulu nama vouchernya.',
        !in_array($discountType, ['fixed', 'percent'], true) => 'Pilih potongan dalam rupiah atau persen.',
        $discountValue === false || $discountValue <= 0 => 'Isi besar potongannya, lebih dari 0.',
        $discountType === 'percent' && $discountValue > 100 => 'Potongan persen paling besar 100.',
        default => null,
    };
    if ($problem !== null) {
        sendResponse('error', $problem, null, 400);
    }
    $db->prepare('INSERT INTO promo_vouchers
                  (code,name,description,discount_type,discount_value,minimum_amount,usage_limit,starts_at,expires_at)
                  VALUES (:code,:name,:description,:type,:value,:minimum,:limit,:starts,:expires)
                  ON DUPLICATE KEY UPDATE name=VALUES(name), description=VALUES(description),
                  discount_type=VALUES(discount_type), discount_value=VALUES(discount_value),
                  minimum_amount=VALUES(minimum_amount), usage_limit=VALUES(usage_limit),
                  starts_at=VALUES(starts_at), expires_at=VALUES(expires_at), is_active=1')
       ->execute([
           ':code' => mb_substr($code, 0, 40), ':name' => $name,
           ':description' => mb_substr(trim((string)($input['description'] ?? '')), 0, 500),
           ':type' => $discountType, ':value' => $discountValue,
           ':minimum' => max(0, (float)($input['minimum_amount'] ?? 0)),
           ':limit' => isset($input['usage_limit']) && $input['usage_limit'] !== '' ? (int)$input['usage_limit'] : null,
           ':starts' => ($input['starts_at'] ?? null) ?: null,
           ':expires' => ($input['expires_at'] ?? null) ?: null,
       ]);
    sendResponse('success', 'Voucher berhasil disimpan.', null, 201);
}
if ($action === 'loyalty_adjust') {
    if (!in_array($user['role'], ['admin', 'manager'], true)) sendResponse('error', 'Poin hanya bisa disesuaikan admin dan manajer.', null, 403);
    $customerId = filter_var($input['customer_id'] ?? null, FILTER_VALIDATE_INT);
    $points = filter_var($input['points'] ?? null, FILTER_VALIDATE_INT);
    $reason = mb_substr(trim((string)($input['reason'] ?? 'Penyesuaian poin')), 0, 160);
    if ($customerId === false || $customerId < 1 || $points === false || $points == 0) sendResponse('error', 'Pilih pelanggannya, lalu isi jumlah poin selain 0.', null, 400);
    $db->prepare('INSERT INTO loyalty_accounts (customer_id, points, lifetime_points)
                  VALUES (:id, GREATEST(:points,0), GREATEST(:lifetime,0))
                  ON DUPLICATE KEY UPDATE points = GREATEST(points + :delta,0),
                  lifetime_points = lifetime_points + GREATEST(:lifetime_delta,0)')
       ->execute([':id' => $customerId, ':points' => max(0, $points),
                  ':lifetime' => max(0, $points), ':delta' => $points,
                  ':lifetime_delta' => max(0, $points)]);
    $db->prepare('INSERT INTO loyalty_transactions (customer_id,points,reason)
                  VALUES (:id,:points,:reason)')
       ->execute([':id' => $customerId, ':points' => $points, ':reason' => $reason]);
    sendResponse('success', 'Poin loyalty diperbarui.', null);
}
if ($action === 'redeem_loyalty') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Poin hanya ada di akun pelanggan.', null, 403);
    $pointsToRedeem = filter_var($input['points'] ?? 100, FILTER_VALIDATE_INT);
    if ($pointsToRedeem === false || $pointsToRedeem < 100 || $pointsToRedeem % 100 !== 0) {
        sendResponse('error', 'Poin ditukar per kelipatan 100.', null, 400);
    }
    $discountValue = ($pointsToRedeem / 100) * 10000;
    $db->beginTransaction();
    try {
        $acc = $db->prepare('SELECT points FROM loyalty_accounts WHERE customer_id = :id FOR UPDATE');
        $acc->execute([':id' => $user['id']]);
        $currentPoints = (int)($acc->fetchColumn() ?: 0);
        if ($currentPoints < $pointsToRedeem) {
            $db->rollBack();
            sendResponse('error', sprintf('Poin Anda baru %d, belum cukup untuk ditukar %d poin.',
                $currentPoints, $pointsToRedeem), null, 409);
        }
        $db->prepare('UPDATE loyalty_accounts SET points = points - :pts WHERE customer_id = :id')
           ->execute([':pts' => $pointsToRedeem, ':id' => $user['id']]);
        $voucherCode = 'LOYAL-' . strtoupper(bin2hex(random_bytes(3)));
        $db->prepare('INSERT INTO promo_vouchers
                      (code, name, description, discount_type, discount_value, minimum_amount, usage_limit, expires_at)
                      VALUES (:code, :name, :desc, "fixed", :val, :min, 1, DATE_ADD(NOW(), INTERVAL 30 DAY))')
           ->execute([
               ':code' => $voucherCode,
               ':name' => 'Voucher poin ' . formatRupiah((float)$discountValue),
               ':desc' => sprintf('Dari penukaran %d poin.', $pointsToRedeem),
               ':val' => $discountValue,
               ':min' => $discountValue,
           ]);
        $db->prepare('INSERT INTO loyalty_transactions (customer_id, points, reason)
                      VALUES (:id, :pts, :reason)')
           ->execute([
               ':id' => $user['id'],
               ':pts' => -$pointsToRedeem,
               // Kodenya harus tetap di akhir: daftar voucher pelanggan
               // dicocokkan dari sini.
               ':reason' => 'Ditukar jadi voucher ' . $voucherCode,
           ]);
        $db->commit();
        sendResponse('success', 'Poin berhasil ditukar menjadi voucher.', [
            'voucher_code' => $voucherCode,
            'discount_value' => $discountValue,
        ], 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix redeem loyalty: ' . $exception->getMessage());
        sendResponse('error', 'Poin Anda belum ditukar. Coba lagi.', null, 500);
    }
}
if ($action === 'referral_use') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Kode teman hanya bisa dipakai di akun pelanggan.', null, 403);
    $code = strtoupper(trim((string)($input['code'] ?? '')));
    $ref = $db->prepare('SELECT id,customer_id,reward_points FROM referral_codes WHERE code=:code');
    $ref->execute([':code' => $code]);
    $row = $ref->fetch(PDO::FETCH_ASSOC);
    if (!$row) sendResponse('error', 'Kode ini tidak ditemukan. Cek lagi tulisannya.', null, 400);
    if ((int)$row['customer_id'] === (int)$user['id']) sendResponse('error', 'Ini kode Anda sendiri. Pakai kode dari teman.', null, 400);
    $db->beginTransaction();
    try {
        $usage = $db->prepare('INSERT IGNORE INTO referral_usages (referral_code_id,new_customer_id,status)
                               VALUES (:referral,:customer,"pending")');
        $usage->execute([':referral' => $row['id'], ':customer' => $user['id']]);
        $db->commit();
        // Satu pelanggan hanya bisa memakai satu kode, sekali saja.
        if (!$usage->rowCount()) sendResponse('error', 'Anda sudah pernah memakai kode teman.', null, 409);
        sendResponse('success', 'Kode referral berhasil dicatat.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollback();
        error_log('SerFix referral: ' . $exception->getMessage());
        sendResponse('error', 'Kode ini belum tercatat. Coba lagi.', null, 500);
    }
}
if ($action === 'subscription') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Jadwal perawatan rutin hanya ada di akun pelanggan.', null, 403);
    $name = mb_substr(trim((string)($input['name'] ?? 'Paket perawatan berkala')), 0, 160);
    $planType = mb_substr(trim((string)($input['plan_type'] ?? 'monthly')), 0, 60);
    $price = max(0, (float)($input['price'] ?? 0));
    $assetId = filter_var($input['asset_id'] ?? null, FILTER_VALIDATE_INT);
    $nextService = $input['next_service_at'] ?? null;
    $subscriptionId = filter_var($input['subscription_id'] ?? null, FILTER_VALIDATE_INT);
    if ($subscriptionId !== false && $subscriptionId !== null) {
        $status = (string)($input['status'] ?? 'active');
        if (!in_array($status, ['active','paused','cancelled'], true)) sendResponse('error', 'Pilih jalan, jeda, atau berhenti untuk jadwal ini.', null, 400);
        $db->prepare('UPDATE maintenance_subscriptions SET status=:status
                      WHERE id=:id AND customer_id=:customer_id')
           ->execute([':status' => $status, ':id' => $subscriptionId, ':customer_id' => $user['id']]);
    } else {
        $db->prepare('INSERT INTO maintenance_subscriptions
                      (customer_id,asset_id,name,plan_type,price,next_service_at)
                      VALUES (:customer_id,:asset_id,:name,:plan_type,:price,:next_service)')
           ->execute([':customer_id' => $user['id'],
                      ':asset_id' => $assetId === false ? null : $assetId,
                      ':name' => $name, ':plan_type' => $planType, ':price' => $price,
                      ':next_service' => $nextService ?: null]);
    }
    sendResponse('success', 'Langganan perawatan berhasil disimpan.', null);
}
if ($action === 'cancellation') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Permintaan batal hanya bisa dikirim pelanggan.', null, 403);
    $requestId = filter_var($input['request_id'] ?? null, FILTER_VALIDATE_INT);
    $reason = mb_substr(trim((string)($input['reason'] ?? '')), 0, 500);
    if ($reason === '') sendResponse('error', 'Tulis dulu alasan membatalkannya.', null, 400);
    $stmt = $db->prepare('SELECT customer_id,status FROM service_requests WHERE id=:id');
    $stmt->execute([':id' => (int)$requestId]);
    $row = $stmt->fetch(PDO::FETCH_ASSOC);
    if (!$row || (int)$row['customer_id'] !== (int)$user['id']) sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 404);
    if (in_array($row['status'], ['completed','cancelled'], true)) sendResponse('error', 'Pesanan ini sudah selesai atau sudah batal.', null, 409);
    $waiting = $db->prepare('SELECT 1 FROM cancellation_requests
                             WHERE service_request_id=:id AND status="pending" LIMIT 1');
    $waiting->execute([':id' => $requestId]);
    if ($waiting->fetchColumn() !== false) sendResponse('error', 'Permintaan batal Anda sudah kami terima. Tunggu jawaban admin.', null, 409);
    $db->prepare('INSERT INTO cancellation_requests (service_request_id,customer_id,reason)
                  VALUES (:request_id,:customer_id,:reason)')
       ->execute([':request_id' => $requestId, ':customer_id' => $user['id'], ':reason' => $reason]);
    notifyUsers($db, staffUserIds($db), $requestId, 'Permintaan batal',
        sprintf('Pesanan #%d: %s', $requestId, $reason), 'cancellation');
    sendResponse('success', 'Permintaan pembatalan dikirim.', null, 201);
}
if ($action === 'decide_cancellation') {
    if (!in_array($user['role'], ['admin', 'manager'], true)) sendResponse('error', 'Permintaan batal hanya bisa dijawab admin dan manajer.', null, 403);
    $cancellationId = filter_var($input['cancellation_id'] ?? null, FILTER_VALIDATE_INT);
    $decision = (string)($input['decision'] ?? '');
    $refundAmount = max(0, (float)($input['refund_amount'] ?? 0));
    $notes = mb_substr(trim((string)($input['notes'] ?? '')), 0, 500);
    if ($cancellationId === false || !in_array($decision, ['approved','rejected'], true)) sendResponse('error', 'Pilih setujui atau tolak untuk permintaan ini.', null, 400);
    $db->beginTransaction();
    $c = $db->prepare('SELECT * FROM cancellation_requests WHERE id=:id FOR UPDATE');
    $c->execute([':id' => $cancellationId]);
    $row = $c->fetch(PDO::FETCH_ASSOC);
    if (!$row || $row['status'] !== 'pending') {
        $db->rollBack();
        sendResponse('error', 'Permintaan batal ini sudah dijawab. Muat ulang daftarnya.', null, 409);
    }
    $db->prepare('UPDATE cancellation_requests SET status=:status, refund_amount=:refund,
                  decision_notes=:notes, decided_by=:decider, decided_at=NOW()
                  WHERE id=:id')
       ->execute([':status' => $decision, ':refund' => $decision === 'approved' ? $refundAmount : 0,
                  ':notes' => $notes, ':decider' => $user['id'], ':id' => $cancellationId]);
    if ($decision === 'approved') {
        $wo = $db->prepare('SELECT id FROM work_orders WHERE service_request_id = :id');
        $wo->execute([':id' => $row['service_request_id']]);
        $woId = $wo->fetchColumn();
        if ($woId !== false) {
            $parts = $db->prepare('SELECT part_id, quantity FROM work_order_parts WHERE work_order_id = :wo');
            $parts->execute([':wo' => $woId]);
            $restore = $db->prepare('UPDATE parts SET stock_quantity = stock_quantity + :qty WHERE id = :id');
            foreach ($parts->fetchAll(PDO::FETCH_ASSOC) as $p) {
                $restore->execute([':qty' => (int)$p['quantity'], ':id' => (int)$p['part_id']]);
            }
            $db->prepare('DELETE FROM work_order_parts WHERE work_order_id = :wo')->execute([':wo' => $woId]);
        }
        $db->prepare('UPDATE service_requests SET status="cancelled" WHERE id=:id')
           ->execute([':id' => $row['service_request_id']]);
        $db->prepare('INSERT INTO service_request_events (service_request_id, actor_id, event_type, description)
                      VALUES (:req, :actor, "cancelled", :desc)')
           ->execute([
               ':req' => (int)$row['service_request_id'],
               ':actor' => $user['id'],
               // Kolomnya 500 karakter, sama panjang dengan alasannya sendiri.
               ':desc' => mb_substr('Dibatalkan atas permintaan pelanggan: ' . $row['reason'], 0, 500),
           ]);
        if ($refundAmount > 0) {
            $payment = $db->prepare('SELECT id FROM payments WHERE service_request_id=:id ORDER BY id DESC LIMIT 1');
            $payment->execute([':id' => $row['service_request_id']]);
            $paymentId = $payment->fetchColumn();
            $db->prepare('INSERT INTO refunds (payment_id,cancellation_id,amount,status,processed_by)
                          VALUES (:payment_id,:cancellation_id,:amount,"pending",:processor)')
               ->execute([':payment_id' => $paymentId ?: null, ':cancellation_id' => $cancellationId,
                          ':amount' => $refundAmount, ':processor' => $user['id']]);
        }
    }
    $cancelRequestId = (int)$row['service_request_id'];
    notifyUsers($db, [(int)$row['customer_id']], $cancelRequestId,
        $decision === 'approved' ? 'Pesanan dibatalkan' : 'Permintaan batal ditolak',
        $decision === 'approved'
            ? sprintf('Pesanan #%d dibatalkan sesuai permintaan Anda.%s%s', $cancelRequestId,
                $refundAmount > 0 ? sprintf(' Dana %s akan kami kembalikan.', formatRupiah($refundAmount)) : '',
                $notes !== '' ? ' Pesan admin: ' . $notes : '')
            : sprintf('Pesanan #%d tetap berjalan.%s', $cancelRequestId,
                $notes !== '' ? ' Alasannya: ' . $notes : ''),
        'cancellation');
    if ($decision === 'approved') {
        notifyUsers($db, [requestParticipantIds($db, $cancelRequestId)['technician']], $cancelRequestId,
            'Pesanan dibatalkan', sprintf('Pesanan #%d dibatalkan atas permintaan pelanggan.', $cancelRequestId), 'request');
    }
    $db->commit();
    sendResponse('success', 'Keputusan pembatalan disimpan.', null);
}
if ($action === 'process_refund') {
    if (!in_array($user['role'], ['admin', 'manager'], true)) {
        sendResponse('error', 'Pengembalian dana hanya bisa diproses admin dan manajer.', null, 403);
    }
    $refundId = filter_var($input['refund_id'] ?? null, FILTER_VALIDATE_INT);
    $status = (string)($input['status'] ?? '');
    $reference = mb_substr(trim((string)($input['reference'] ?? '')), 0, 160);
    if ($refundId === false || $refundId === null || !in_array($status, ['processed', 'rejected'], true)) {
        sendResponse('error', 'Pilih sudah dikirim atau tolak untuk pengembalian ini.', null, 400);
    }
    $db->beginTransaction();
    try {
        $stmt = $db->prepare('SELECT r.*, COALESCE(p.customer_id, cr.customer_id) AS customer_id,
                                     COALESCE(p.service_request_id, cr.service_request_id) AS service_request_id
                              FROM refunds r
                              LEFT JOIN payments p ON p.id = r.payment_id
                              LEFT JOIN cancellation_requests cr ON cr.id = r.cancellation_id
                              WHERE r.id = :id FOR UPDATE');
        $stmt->execute([':id' => $refundId]);
        $refund = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$refund || $refund['status'] !== 'pending') {
            $db->rollBack();
            sendResponse('error', 'Pengembalian dana ini sudah diproses. Muat ulang daftarnya.', null, 409);
        }
        $db->prepare('UPDATE refunds SET status = :status, reference = :ref, processed_by = :proc WHERE id = :id')
           ->execute([':status' => $status, ':ref' => $reference, ':proc' => $user['id'], ':id' => $refundId]);
        if ($status === 'processed' && !empty($refund['payment_id'])) {
            $db->prepare('UPDATE payments SET status = "refunded" WHERE id = :pid')
               ->execute([':pid' => (int)$refund['payment_id']]);
        }
        if (!empty($refund['customer_id'])) {
            $refundText = sprintf('%s untuk pesanan #%d', formatRupiah((float)$refund['amount']),
                (int)$refund['service_request_id']);
            notifyUsers($db, [(int)$refund['customer_id']], (int)$refund['service_request_id'],
                $status === 'processed' ? 'Dana sudah dikembalikan' : 'Dana tidak dikembalikan',
                $status === 'processed'
                    ? sprintf('%s sudah kami kirim.%s', $refundText,
                        $reference !== '' ? ' Nomor referensinya ' . $reference . '.' : '')
                    : sprintf('%s tidak jadi kami kembalikan.', $refundText),
                'payment');
        }
        $db->commit();
        sendResponse('success', 'Status refund diperbarui.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix refund: ' . $exception->getMessage());
        sendResponse('error', 'Pengembalian dana ini belum tersimpan. Coba lagi.', null, 500);
    }
}
if ($action === 'route') {
    if (!in_array($user['role'], ['admin', 'manager'], true)) sendResponse('error', 'Rute hanya bisa diatur admin dan manajer.', null, 403);
    $technicianId = filter_var($input['technician_id'] ?? null, FILTER_VALIDATE_INT);
    $date = trim((string)($input['route_date'] ?? date('Y-m-d')));
    $sequence = $input['sequence'] ?? [];
    if ($technicianId === false || $technicianId < 1 || !is_array($sequence)) sendResponse('error', 'Pilih dulu teknisinya, lalu isi urutan kunjungannya.', null, 400);
    $db->prepare('INSERT INTO technician_routes (technician_id,route_date,sequence_json,optimized_distance_km)
                  VALUES (:technician_id,:route_date,:sequence,:distance)
                  ON DUPLICATE KEY UPDATE sequence_json=VALUES(sequence_json),
                  optimized_distance_km=VALUES(optimized_distance_km)')
       ->execute([':technician_id' => $technicianId, ':route_date' => $date,
                  ':sequence' => json_encode(array_values($sequence), JSON_UNESCAPED_UNICODE),
                  ':distance' => isset($input['distance_km']) ? (float)$input['distance_km'] : null]);
    sendResponse('success', 'Rute teknisi disimpan.', null);
}
if ($action === 'attendance_checkin') {
    if ($user['role'] !== 'technician') sendResponse('error', 'Absen hanya untuk teknisi.', null, 403);
    $open = $db->prepare('SELECT checkin_at FROM technician_attendance
                          WHERE technician_id=:id AND checkout_at IS NULL ORDER BY id DESC LIMIT 1');
    $open->execute([':id' => $user['id']]);
    $openSince = $open->fetchColumn();
    if ($openSince !== false) {
        sendResponse('error', sprintf('Anda sudah absen masuk%s. Absen pulang dulu.',
            $openSince ? ' sejak ' . formatSchedule((string)$openSince) : ''), null, 409);
    }
    $lat = filter_var($input['latitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $lng = filter_var($input['longitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $db->prepare('INSERT INTO technician_attendance
                  (technician_id,checkin_at,checkin_latitude,checkin_longitude,status)
                  VALUES (:id,NOW(),:lat,:lng,"present")')
       ->execute([':id' => $user['id'], ':lat' => $lat === false ? null : $lat,
                  ':lng' => $lng === false ? null : $lng]);
    sendResponse('success', 'Check-in berhasil.', null, 201);
}
if ($action === 'attendance_checkout') {
    if ($user['role'] !== 'technician') sendResponse('error', 'Absen hanya untuk teknisi.', null, 403);
    $lat = filter_var($input['latitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $lng = filter_var($input['longitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $checkout = $db->prepare('UPDATE technician_attendance SET checkout_at=NOW(),
                              checkout_latitude=:lat, checkout_longitude=:lng
                              WHERE technician_id=:id AND checkout_at IS NULL
                              ORDER BY id DESC LIMIT 1');
    $checkout->execute([':lat' => $lat === false ? null : $lat,
                        ':lng' => $lng === false ? null : $lng, ':id' => $user['id']]);
    if (!$checkout->rowCount()) {
        sendResponse('error', 'Anda belum absen masuk, jadi belum bisa absen pulang.', null, 409);
    }
    sendResponse('success', 'Check-out berhasil.', null);
}
if ($action === 'shift') {
    if ($user['role'] !== 'admin') sendResponse('error', 'Shift hanya bisa diatur admin.', null, 403);
    $name = mb_substr(trim((string)($input['name'] ?? '')), 0, 80);
    $starts = (string)($input['starts_at'] ?? '');
    $ends = (string)($input['ends_at'] ?? '');
    $days = $input['days'] ?? [];
    $technicianId = filter_var($input['technician_id'] ?? null, FILTER_VALIDATE_INT);
    $workDate = trim((string)($input['work_date'] ?? ''));
    if ($name === '' || !$technicianId || $workDate === '') sendResponse('error', 'Pilih teknisi dan tanggalnya, lalu isi nama shift.', null, 400);
    $db->prepare('INSERT INTO technician_shifts (name,starts_at,ends_at,days_json)
                  VALUES (:name,:starts,:ends,:days)')
       ->execute([':name' => $name, ':starts' => $starts ?: '08:00:00',
                  ':ends' => $ends ?: '17:00:00',
                  ':days' => json_encode(is_array($days) ? array_values($days) : [], JSON_UNESCAPED_UNICODE)]);
    $shiftId = (int)$db->lastInsertId();
    $db->prepare('INSERT INTO technician_shift_assignments (shift_id,technician_id,work_date)
                  VALUES (:shift_id,:technician_id,:work_date)
                  ON DUPLICATE KEY UPDATE shift_id=VALUES(shift_id),status="scheduled"')
       ->execute([':shift_id' => $shiftId, ':technician_id' => $technicianId, ':work_date' => $workDate]);
    sendResponse('success', 'Shift teknisi disimpan.', null, 201);
}
if ($action === 'permission') {
    if ($user['role'] !== 'admin') sendResponse('error', 'Permission hanya dapat dikelola admin.', null, 403);
    $role = (string)($input['role'] ?? '');
    $key = mb_substr(trim((string)($input['permission_key'] ?? '')), 0, 100);
    $allowed = !empty($input['is_allowed']);
    if (!in_array($role, ['customer','technician','admin','manager'], true) || $key === '') sendResponse('error', 'Role atau permission tidak valid.', null, 400);
    $db->prepare('INSERT INTO role_permissions (role,permission_key,is_allowed)
                  VALUES (:role,:permission_key,:allowed)
                  ON DUPLICATE KEY UPDATE is_allowed=VALUES(is_allowed)')
       ->execute([':role' => $role, ':permission_key' => $key, ':allowed' => $allowed ? 1 : 0]);
    sendResponse('success', 'Permission diperbarui.', null);
}
if ($action === 'backup') {
    if ($user['role'] !== 'admin') sendResponse('error', 'Cadangan hanya bisa dibuat admin.', null, 403);
    $backupDir = dirname(__DIR__) . '/../backups';
    if (!is_dir($backupDir)) mkdir($backupDir, 0750, true);
    $fileName = 'serfix-' . date('Ymd-His') . '-' . bin2hex(random_bytes(4)) . '.sql';
    $filePath = $backupDir . DIRECTORY_SEPARATOR . $fileName;
    $insert = $db->prepare('INSERT INTO backup_jobs (triggered_by,status,started_at)
                            VALUES (:actor,"pending",NOW())');
    $insert->execute([':actor' => $user['id']]);
    $jobId = (int)$db->lastInsertId();
    $tables = $db->query('SHOW TABLES')->fetchAll(PDO::FETCH_COLUMN);
    $dump = "-- SerFix database backup generated " . date('c') . "\n";
    $dump .= "SET FOREIGN_KEY_CHECKS=0;\n";
    foreach ($tables as $table) {
        $escaped = str_replace('`', '``', (string)$table);
        $create = $db->query('SHOW CREATE TABLE `' . $escaped . '`')->fetch(PDO::FETCH_ASSOC);
        $dump .= "\n" . ($create['Create Table'] ?? '') . ";\n";
    }
    $dump .= "SET FOREIGN_KEY_CHECKS=1;\n";
    if (!file_put_contents($filePath, $dump)) {
        $db->prepare('UPDATE backup_jobs SET status="failed",error_message="Gagal menyimpan file backup",completed_at=NOW() WHERE id=:id')
           ->execute([':id' => $jobId]);
        sendResponse('error', 'Cadangan belum tersimpan. Cek izin tulis folder backups di server.', null, 500);
    }
    $db->prepare('UPDATE backup_jobs SET status="completed",file_path=:path,completed_at=NOW() WHERE id=:id')
       ->execute([':path' => 'backups/' . $fileName, ':id' => $jobId]);
    sendResponse('success', 'Backup database berhasil dibuat.', ['job_id' => $jobId, 'file' => 'backups/' . $fileName], 201);
}
if ($action === 'notification') {
    $title = trim((string)($input['title'] ?? ''));
    $message = trim((string)($input['message'] ?? ''));
    if ($title === '' || $message === '') sendResponse('error', 'Isi dulu judul dan pesannya.', null, 400);
    notifyUsers($db, [(int)$user['id']], $requestId ?: null, $title, $message, 'general');
    sendResponse('success', 'Notifikasi berhasil dibuat.', null, 201);
}
if ($action === 'register_push') {
    $token = trim((string)($input['token'] ?? ''));
    $platform = trim((string)($input['platform'] ?? 'unknown'));
    if ($token === '' || mb_strlen($token) > 500) {
     sendResponse('error', 'Token perangkat tidak valid.', null, 400);
    }
    $previousToken = trim((string)($input['previous_token'] ?? ''));
    // Satu token = satu perangkat: bila perangkat dipakai akun lain, pindahkan
    // tokennya. Token lama (setelah refresh) dan token usang (>90 hari) dihapus.
    $db->prepare('DELETE FROM push_devices WHERE token = :token AND user_id <> :user_id')
       ->execute([':token' => $token, ':user_id' => $user['id']]);
    if ($previousToken !== '' && $previousToken !== $token) {
        $db->prepare('DELETE FROM push_devices WHERE token = :token AND user_id = :user_id')
           ->execute([':token' => $previousToken, ':user_id' => $user['id']]);
    }
    $db->prepare('DELETE FROM push_devices WHERE user_id = :user_id
                  AND updated_at < DATE_SUB(NOW(), INTERVAL 90 DAY)')
       ->execute([':user_id' => $user['id']]);
    $db->prepare('INSERT INTO push_devices (user_id, token, platform)
               VALUES (:user_id, :token, :platform)
               ON DUPLICATE KEY UPDATE platform = VALUES(platform), updated_at = CURRENT_TIMESTAMP')
    ->execute([':user_id' => $user['id'], ':token' => $token,
               ':platform' => mb_substr($platform, 0, 30)]);
    sendResponse('success', 'Perangkat berhasil didaftarkan untuk notifikasi push.', null);
}
if ($action === 'unregister_push') {
    $token = trim((string)($input['token'] ?? ''));
    if ($token !== '') {
        $db->prepare('DELETE FROM push_devices WHERE token = :token AND user_id = :user_id')
           ->execute([':token' => $token, ':user_id' => $user['id']]);
    }
    sendResponse('success', 'Perangkat tidak lagi menerima notifikasi push.', null);
}
if ($action === 'asset') {
    if ($user['role'] !== 'customer') {
     sendResponse('error', 'Daftar perangkat hanya ada di akun pelanggan.', null, 403);
    }
    $assetId = filter_var($input['asset_id'] ?? null, FILTER_VALIDATE_INT);
    $name = trim((string)($input['name'] ?? ''));
    if ($name === '' || mb_strlen($name) > 160) {
     sendResponse('error', 'Tulis nama perangkatnya, maksimal 160 karakter.', null, 400);
    }
    $categoryId = filter_var($input['category_id'] ?? null, FILTER_VALIDATE_INT);
    $nextService = $input['next_service_at'] ?? null;
    $nextServiceDate = null;
    if (is_string($nextService) && $nextService !== '') {
     try { $nextServiceDate = (new DateTimeImmutable($nextService))->format('Y-m-d'); }
     catch (Throwable) { sendResponse('error', 'Tanggal servis berikutnya tidak terbaca. Pilih ulang tanggalnya.', null, 400); }
    }
    if ($assetId !== false && $assetId !== null && $assetId > 0) {
        $stmt = $db->prepare('UPDATE customer_assets
                              SET name = :name, category_id = :category_id, brand = :brand,
                                  model = :model, serial_number = :serial,
                                  next_service_at = :next_service, notes = :notes
                              WHERE id = :id AND customer_id = :customer_id');
        $stmt->execute([
            ':id' => $assetId,
            ':customer_id' => $user['id'],
            ':name' => $name,
            ':category_id' => $categoryId === false ? null : $categoryId,
            ':brand' => mb_substr(trim((string)($input['brand'] ?? '')), 0, 120),
            ':model' => mb_substr(trim((string)($input['model'] ?? '')), 0, 120),
            ':serial' => mb_substr(trim((string)($input['serial_number'] ?? '')), 0, 160),
            ':next_service' => $nextServiceDate,
            ':notes' => mb_substr(trim((string)($input['notes'] ?? '')), 0, 500),
        ]);
        sendResponse('success', 'Aset pelanggan berhasil diperbarui.', null);
    }
    $db->prepare('INSERT INTO customer_assets
               (customer_id, name, category_id, brand, model, serial_number, installed_at, next_service_at, notes)
               VALUES (:customer_id, :name, :category_id, :brand, :model, :serial, :installed, :next_service, :notes)')
    ->execute([
       ':customer_id' => $user['id'], ':name' => $name,
       ':category_id' => $categoryId === false ? null : $categoryId,
       ':brand' => mb_substr(trim((string)($input['brand'] ?? '')), 0, 120),
       ':model' => mb_substr(trim((string)($input['model'] ?? '')), 0, 120),
       ':serial' => mb_substr(trim((string)($input['serial_number'] ?? '')), 0, 160),
       ':installed' => null,
       ':next_service' => $nextServiceDate,
       ':notes' => mb_substr(trim((string)($input['notes'] ?? '')), 0, 500),
    ]);
    sendResponse('success', 'Aset pelanggan berhasil ditambahkan.', null, 201);
}
if ($action === 'delete_asset') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Daftar perangkat hanya ada di akun pelanggan.', null, 403);
    $assetId = filter_var($input['asset_id'] ?? null, FILTER_VALIDATE_INT);
    if ($assetId === false || $assetId === null || $assetId < 1) {
        sendResponse('error', 'Perangkat ini sudah tidak ada di daftar Anda.', null, 400);
    }
    $stmt = $db->prepare('DELETE FROM customer_assets WHERE id = :id AND customer_id = :customer_id');
    $stmt->execute([':id' => $assetId, ':customer_id' => $user['id']]);
    if (!$stmt->rowCount()) {
        sendResponse('error', 'Perangkat ini sudah tidak ada di daftar Anda.', null, 404);
    }
    sendResponse('success', 'Aset pelanggan berhasil dihapus.', null);
}
if ($action === 'offline_sync') {
    $mutations = $input['mutations'] ?? [];
    if (!is_array($mutations)) sendResponse('error', 'Daftar sinkronisasi tidak valid.', null, 400);
    $pending = [];
    $stmt = $db->prepare('INSERT IGNORE INTO offline_mutations
                       (user_id, client_mutation_id, endpoint, payload_json, status)
                      VALUES (:user_id, :mutation_id, :endpoint, :payload, "pending")');
    foreach ($mutations as $mutation) {
     if (!is_array($mutation)) continue;
     $id = trim((string)($mutation['id'] ?? ''));
     $endpoint = trim((string)($mutation['endpoint'] ?? ''));
     if ($id === '' || mb_strlen($id) > 100 || $endpoint === '') continue;
     $stmt->execute([
         ':user_id' => $user['id'], ':mutation_id' => $id,
         ':endpoint' => mb_substr($endpoint, 0, 255),
         ':payload' => json_encode($mutation['payload'] ?? [], JSON_UNESCAPED_UNICODE),
     ]);
     $pending[] = $id;
    }
    sendResponse('success', 'Perubahan offline telah diterima untuk diproses.',
       ['pending_ids' => $pending, 'synced_ids' => []]);
}

if ($requestId === false || $requestId === null || !canAccessRequest($db, $user, (int)$requestId)) {
    sendResponse('error', 'Pesanan ini tidak ditemukan, atau bukan milik Anda.', null, 404);
}

if ($action === 'message') {
    $message = trim((string)($input['message'] ?? ''));
    if ($message === '' || mb_strlen($message) > 5000) {
        sendResponse('error', 'Tulis dulu pesannya, maksimal 5.000 karakter.', null, 400);
    }
    $db->prepare('INSERT INTO service_messages (service_request_id, sender_id, message)
                  VALUES (:request_id, :sender_id, :message)')
       ->execute([':request_id' => $requestId, ':sender_id' => $user['id'], ':message' => $message]);
    $participants = requestParticipantIds($db, (int)$requestId);
    notifyUsers($db, [$participants['customer'], $participants['technician']], (int)$requestId,
        'Pesan baru dari ' . $user['name'],
        mb_strlen($message) > 140 ? mb_substr($message, 0, 137) . '...' : $message,
        'message', (int)$user['id']);
    sendResponse('success', 'Pesan berhasil dikirim.', null, 201);
}

if ($action === 'tracking') {
    if (!in_array($user['role'], ['technician', 'admin'], true)) {
        sendResponse('error', 'Perjalanan hanya bisa diperbarui teknisi dan admin.', null, 403);
    }
    $status = (string)($input['status'] ?? 'heading');
    if (!in_array($status, ['not_started','heading','arrived','working','completed'], true)) {
        sendResponse('error', 'Pilih sedang di jalan atau sudah tiba.', null, 400);
    }
    $latitude = filter_var($input['latitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $longitude = filter_var($input['longitude'] ?? null, FILTER_VALIDATE_FLOAT);
    $eta = filter_var($input['eta_minutes'] ?? null, FILTER_VALIDATE_INT);
    $note = mb_substr(trim((string)($input['note'] ?? '')), 0, 500);
    $previous = $db->prepare('SELECT status FROM service_tracking WHERE service_request_id = :request_id');
    $previous->execute([':request_id' => $requestId]);
    $previousStatus = $previous->fetchColumn();
    $db->prepare('INSERT INTO service_tracking
                  (service_request_id, status, latitude, longitude, eta_minutes, note)
                  VALUES (:request_id, :status, :latitude, :longitude, :eta, :note)
                  ON DUPLICATE KEY UPDATE status=VALUES(status), latitude=VALUES(latitude),
                  longitude=VALUES(longitude), eta_minutes=VALUES(eta_minutes), note=VALUES(note)')
       ->execute([':request_id' => $requestId, ':status' => $status,
                  ':latitude' => $latitude === false ? null : $latitude,
                  ':longitude' => $longitude === false ? null : $longitude,
                  ':eta' => $eta === false ? null : $eta, ':note' => $note !== '' ? $note : null]);
    if ($previousStatus !== $status && in_array($status, ['heading', 'arrived'], true)) {
        $who = $user['role'] === 'technician' ? $user['name'] : 'Teknisi';
        notifyUsers($db, [requestParticipantIds($db, (int)$requestId)['customer']], (int)$requestId,
            $status === 'heading' ? 'Teknisi sedang di jalan' : 'Teknisi sudah tiba',
            $status === 'heading'
                ? sprintf('%s menuju alamat Anda untuk pesanan #%d.%s', $who, $requestId,
                    $eta ? sprintf(' Perkiraan sampai %d menit lagi.', $eta) : '')
                : sprintf('%s sudah sampai di alamat Anda untuk pesanan #%d.', $who, $requestId),
            'request');
    }
    sendResponse('success', 'Status pelacakan diperbarui.', null);
}

if ($action === 'attachment') {
    $kind = (string)($input['kind'] ?? 'other');
    if (!in_array($kind, ['damage','repair','payment','signature','other'], true)) {
        sendResponse('error', 'Pilih dulu jenis fotonya.', null, 400);
    }
    $base64 = (string)($input['base64'] ?? '');
    $fileName = preg_replace('/[^a-zA-Z0-9._-]/', '_', (string)($input['file_name'] ?? 'lampiran.jpg'));
    $data = base64_decode($base64, true);
    if ($base64 === '' || $data === false) {
        sendResponse('error', 'Fotonya tidak terbaca. Pilih ulang fotonya.', null, 400);
    }
    if (strlen($data) > 5 * 1024 * 1024) {
        sendResponse('error', 'Ukuran foto maksimal 5 MB. Pilih foto yang lebih kecil.', null, 400);
    }
    $uploadDir = dirname(__DIR__) . '/uploads/';
    if (!is_dir($uploadDir)) mkdir($uploadDir, 0755, true);
    $safeName = time() . '_' . bin2hex(random_bytes(6)) . '_' . $fileName;
    if (!file_put_contents($uploadDir . $safeName, $data)) {
        sendResponse('error', 'Fotonya belum tersimpan. Coba unggah lagi.', null, 500);
    }
    $db->prepare('INSERT INTO service_attachments
                  (service_request_id, uploaded_by, kind, file_name, file_path)
                  VALUES (:request_id, :uploaded_by, :kind, :file_name, :file_path)')
       ->execute([':request_id' => $requestId, ':uploaded_by' => $user['id'],
                  ':kind' => $kind, ':file_name' => $fileName,
                  ':file_path' => 'uploads/' . $safeName]);
    sendResponse('success', 'Lampiran berhasil diunggah.', ['file_name' => $safeName], 201);
}

if ($action === 'reschedule') {
    $scheduledAt = $input['scheduled_at'] ?? '';
    try {
        $scheduled = (new DateTimeImmutable((string)$scheduledAt))->format('Y-m-d H:i:s');
        if (new DateTimeImmutable($scheduled) <= new DateTimeImmutable()) throw new Exception();
    } catch (Throwable) {
        sendResponse('error', 'Pilih jadwal baru yang belum lewat.', null, 400);
    }
    if (!in_array($user['role'], ['customer', 'admin'], true)) {
        sendResponse('error', 'Jadwal hanya bisa diubah pelanggan dan admin.', null, 403);
    }
    $db->prepare('UPDATE service_requests SET requested_at = :scheduled_at,
                  status = IF(status = "assigned", "requested", status)
                  WHERE id = :request_id')
       ->execute([':scheduled_at' => $scheduled, ':request_id' => $requestId]);
    $db->prepare('UPDATE service_requests SET technician_id = NULL
                  WHERE id = :request_id AND status = "requested"')
       ->execute([':request_id' => $requestId]);
    $participants = requestParticipantIds($db, (int)$requestId);
    notifyUsers($db, [$participants['customer'], $participants['technician'], ...staffUserIds($db)],
        (int)$requestId, 'Jadwal diubah',
        sprintf('Pesanan #%d dipindah ke %s.', $requestId, formatSchedule($scheduled)),
        'schedule', (int)$user['id']);
    sendResponse('success', 'Jadwal servis diperbarui.', null);
}
if ($action === 'propose_reschedule') {
    if (!in_array($user['role'], ['customer', 'admin', 'technician'], true)) {
        sendResponse('error', 'Akun Anda tidak bisa mengusulkan jadwal.', null, 403);
    }
    $scheduledAt = $input['scheduled_at'] ?? '';
    try {
        $scheduled = (new DateTimeImmutable((string)$scheduledAt))->format('Y-m-d H:i:s');
        if (new DateTimeImmutable($scheduled) <= new DateTimeImmutable()) throw new Exception();
    } catch (Throwable) {
        sendResponse('error', 'Pilih jadwal baru yang belum lewat.', null, 400);
    }
    $reason = mb_substr(trim((string)($input['reason'] ?? '')), 0, 500);
    $db->beginTransaction();
    try {
        $stmt = $db->prepare('SELECT technician_id, duration_minutes FROM service_requests WHERE id = :id FOR UPDATE');
        $stmt->execute([':id' => $requestId]);
        $request = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$request) {
            $db->rollBack();
            sendResponse('error', 'Pesanan ini tidak ditemukan.', null, 404);
        }
        if (!empty($request['technician_id'])) {
            $conflict = $db->prepare('SELECT id FROM service_requests
                                      WHERE technician_id = :technician_id
                                        AND id != :request_id
                                        AND status IN ("assigned","in_progress","waiting_approval")
                                        AND requested_at < TIMESTAMPADD(MINUTE, :duration, :start)
                                        AND TIMESTAMPADD(MINUTE, duration_minutes, requested_at) > :slot_start
                                      LIMIT 1');
            $conflict->execute([
                ':technician_id' => (int)$request['technician_id'],
                ':request_id' => $requestId,
                ':duration' => (int)$request['duration_minutes'],
                ':start' => $scheduled,
                ':slot_start' => $scheduled,
            ]);
            if ($conflict->fetchColumn() !== false) {
                $db->rollBack();
                sendResponse('error', 'Teknisinya sudah punya pekerjaan lain di jam itu. Pilih jam lain.', null, 409);
            }
        }
        $db->prepare('UPDATE reschedule_proposals SET status = "cancelled"
                      WHERE service_request_id = :request_id AND status = "pending"')
           ->execute([':request_id' => $requestId]);
        $db->prepare('INSERT INTO reschedule_proposals
                      (service_request_id, proposed_by, proposed_at, reason)
                      VALUES (:request_id, :proposed_by, :proposed_at, :reason)')
           ->execute([':request_id' => $requestId, ':proposed_by' => $user['id'],
                      ':proposed_at' => $scheduled, ':reason' => $reason]);
        $proposedText = formatSchedule($scheduled);
        $db->prepare('INSERT INTO service_request_events
                      (service_request_id, actor_id, event_type, description)
                      VALUES (:request_id, :actor_id, "reschedule_proposed", :description)')
           ->execute([':request_id' => $requestId, ':actor_id' => $user['id'],
                      ':description' => sprintf('%s mengusulkan jadwal baru: %s.', $user['name'], $proposedText)]);
        $participants = requestParticipantIds($db, (int)$requestId);
        notifyUsers($db, [$participants['customer'], $participants['technician']], (int)$requestId,
            'Usulan jadwal baru',
            sprintf('%s mengusulkan %s untuk pesanan #%d.', $user['name'], $proposedText, $requestId),
            'schedule', (int)$user['id']);
        $db->commit();
        sendResponse('success', 'Usulan jadwal berhasil dikirim.', null, 201);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix reschedule proposal: ' . $exception->getMessage());
        sendResponse('error', 'Usulan jadwal belum terkirim. Coba lagi.', null, 500);
    }
}
if ($action === 'respond_reschedule') {
    $proposalId = filter_var($input['proposal_id'] ?? null, FILTER_VALIDATE_INT);
    $decision = $input['decision'] ?? '';
    if ($proposalId === false || $proposalId === null ||
        !in_array($decision, ['approved', 'rejected'], true)) {
        sendResponse('error', 'Pilih setuju atau tolak untuk usulan ini.', null, 400);
    }
    $db->beginTransaction();
    try {
        $proposal = $db->prepare('SELECT rp.*, sr.customer_id, sr.technician_id, sr.duration_minutes
                                  FROM reschedule_proposals rp
                                  JOIN service_requests sr ON sr.id = rp.service_request_id
                                  WHERE rp.id = :id AND rp.service_request_id = :request_id
                                    AND rp.status = "pending" FOR UPDATE');
        $proposal->execute([':id' => $proposalId, ':request_id' => $requestId]);
        $row = $proposal->fetch(PDO::FETCH_ASSOC);
        if (!$row) {
            $db->rollBack();
            sendResponse('error', 'Usulan ini sudah dijawab atau sudah diganti yang baru.', null, 409);
        }
        $isSelf = (int)$row['proposed_by'] === (int)$user['id'];
        $proposedByCustomer = (int)$row['proposed_by'] === (int)$row['customer_id'];
        $canRespond = !$isSelf && (
            in_array($user['role'], ['admin', 'manager'], true) ||
            ($proposedByCustomer && $user['role'] === 'technician' && (int)$row['technician_id'] === (int)$user['id']) ||
            (!$proposedByCustomer && $user['role'] === 'customer' && (int)$row['customer_id'] === (int)$user['id'])
        );
        if (!$canRespond) {
            $db->rollBack();
            sendResponse('error', 'Usulan ini dijawab pihak yang menerimanya, atau admin.', null, 403);
        }
        if ($decision === 'approved' && !empty($row['technician_id'])) {
            $conflict = $db->prepare('SELECT id FROM service_requests
                                      WHERE technician_id = :technician_id
                                        AND id != :request_id
                                        AND status IN ("assigned","in_progress","waiting_approval")
                                        AND requested_at < TIMESTAMPADD(MINUTE, :duration, :start)
                                        AND TIMESTAMPADD(MINUTE, duration_minutes, requested_at) > :slot_start
                                      LIMIT 1');
            $conflict->execute([
                ':technician_id' => (int)$row['technician_id'],
                ':request_id' => $requestId,
                ':duration' => (int)$row['duration_minutes'],
                ':start' => $row['proposed_at'],
                ':slot_start' => $row['proposed_at'],
            ]);
            if ($conflict->fetchColumn() !== false) {
                $db->rollBack();
                sendResponse('error', 'Teknisinya sudah punya pekerjaan lain di jam itu. Pilih jam lain.', null, 409);
            }
        }
        $db->prepare('UPDATE reschedule_proposals SET status = :status, responded_at = NOW()
                      WHERE id = :id')
           ->execute([':status' => $decision, ':id' => $proposalId]);
        if ($decision === 'approved') {
            $db->prepare('UPDATE service_requests SET requested_at = :scheduled_at
                          WHERE id = :request_id')
               ->execute([':scheduled_at' => $row['proposed_at'], ':request_id' => $requestId]);
        }
        $db->prepare('INSERT INTO service_request_events
                      (service_request_id, actor_id, event_type, description)
                      VALUES (:request_id, :actor_id, :type, :desc)')
           ->execute([
               ':request_id' => $requestId,
               ':actor_id' => $user['id'],
               ':type' => $decision === 'approved' ? 'reschedule_approved' : 'reschedule_rejected',
               ':desc' => sprintf(
                   $decision === 'approved'
                       ? '%s menyetujui jadwal baru: %s.'
                       : '%s menolak jadwal baru: %s. Jadwal lama tetap berlaku.',
                   $user['name'], formatSchedule((string)$row['proposed_at'])),
           ]);
        $participants = requestParticipantIds($db, (int)$requestId);
        notifyUsers($db, [$participants['customer'], $participants['technician'], (int)$row['proposed_by']],
            (int)$requestId,
            $decision === 'approved' ? 'Jadwal baru disetujui' : 'Usulan jadwal ditolak',
            $decision === 'approved'
                ? sprintf('%s setuju. Pesanan #%d dipindah ke %s.', $user['name'], $requestId,
                    formatSchedule((string)$row['proposed_at']))
                : sprintf('%s menolak %s. Jadwal pesanan #%d tidak berubah.', $user['name'],
                    formatSchedule((string)$row['proposed_at']), $requestId),
            'schedule', (int)$user['id']);
        $db->commit();
        sendResponse('success', $decision === 'approved' ? 'Jadwal baru disetujui.' : 'Jadwal baru ditolak.', null);
    } catch (Throwable $exception) {
        if ($db->inTransaction()) $db->rollBack();
        error_log('SerFix reschedule response: ' . $exception->getMessage());
        sendResponse('error', 'Jawaban Anda belum tersimpan. Coba lagi.', null, 500);
    }
}

if ($action === 'review') {
    if ($user['role'] !== 'customer') sendResponse('error', 'Ulasan hanya bisa ditulis pelanggan.', null, 403);
    $stmt = $db->prepare('SELECT technician_id, status FROM service_requests WHERE id = :request_id');
    $stmt->execute([':request_id' => $requestId]);
    $request = $stmt->fetch(PDO::FETCH_ASSOC);
    if (!$request || $request['status'] !== 'completed' || (int)$request['technician_id'] < 1) {
        sendResponse('error', 'Ulasan bisa ditulis setelah servisnya selesai.', null, 409);
    }
    $rating = filter_var($input['rating'] ?? null, FILTER_VALIDATE_INT);
    $review = mb_substr(trim((string)($input['review'] ?? '')), 0, 1000);
    if ($rating === false || $rating < 1 || $rating > 5) {
        sendResponse('error', 'Pilih dulu 1 sampai 5 bintang.', null, 400);
    }
    $db->prepare('INSERT INTO service_reviews
                  (service_request_id, customer_id, technician_id, rating, review)
                  VALUES (:request_id, :customer_id, :technician_id, :rating, :review)
                  ON DUPLICATE KEY UPDATE rating=VALUES(rating), review=VALUES(review)')
       ->execute([':request_id' => $requestId, ':customer_id' => $user['id'],
                  ':technician_id' => (int)$request['technician_id'],
                  ':rating' => $rating, ':review' => $review]);
    sendResponse('success', 'Ulasan berhasil disimpan.', null);
}

sendResponse('error', 'Aksi tidak dikenal.', null, 403);
