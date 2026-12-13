-- ====================================================================
-- SerFix - struktur database lengkap dan data awal
--
-- Untuk pemasangan baru, cukup impor berkas ini. Database serfix_db,
-- semua tabel, katalog layanan, dan suku cadang awal langsung dibuat.
--
-- Berkas ini tidak menghapus apa pun. Bila terimpor dua kali, tabel dan
-- data yang sudah ada dibiarkan apa adanya.
--
-- Folder migrations hanya untuk memperbarui database SerFix versi lama.
-- ====================================================================
CREATE DATABASE IF NOT EXISTS `serfix_db`
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE `serfix_db`;

-- ====================================================================
-- 1. Akun dan login
-- ====================================================================

-- Akun aplikasi: pelanggan, teknisi, admin, dan manajer.
CREATE TABLE IF NOT EXISTS `users` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(100) NOT NULL,
  `email` VARCHAR(150) NOT NULL UNIQUE,
  `phone` VARCHAR(30) NULL,
  `emergency_phone` VARCHAR(30) NULL,
  `two_factor_enabled` TINYINT(1) NOT NULL DEFAULT 0,
  `two_factor_secret` VARCHAR(64) NULL,
  `password_hash` VARCHAR(255) NOT NULL,
  `role` ENUM('customer', 'technician', 'admin', 'manager') NOT NULL DEFAULT 'customer',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Sesi login aplikasi. Yang disimpan hanya hash token, bukan token aslinya.
CREATE TABLE IF NOT EXISTS `user_sessions` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` INT UNSIGNED NOT NULL,
  `token_hash` CHAR(64) NOT NULL UNIQUE,
  `expires_at` DATETIME NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_user_sessions_expiry` (`expires_at`),
  CONSTRAINT `fk_user_sessions_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Akun untuk masuk ke panel web, terpisah dari akun aplikasi.
CREATE TABLE IF NOT EXISTS `admin_users` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `email` VARCHAR(150) NOT NULL UNIQUE,
  `password_hash` VARCHAR(255) NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Kode untuk mengganti password yang lupa, disimpan sebagai hash.
CREATE TABLE IF NOT EXISTS `password_reset_otps` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` INT UNSIGNED NOT NULL,
  `otp_hash` CHAR(64) NOT NULL,
  `expires_at` DATETIME NOT NULL,
  `attempts` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `used_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_password_otp_user_expiry` (`user_id`, `expires_at`),
  CONSTRAINT `fk_password_otp_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Catatan percobaan masuk, untuk menahan percobaan yang terlalu sering salah.
CREATE TABLE IF NOT EXISTS `login_attempts` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `email` VARCHAR(150) NOT NULL,
  `ip_address` VARCHAR(45) NOT NULL,
  `successful` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_login_attempt_email_time` (`email`, `created_at`),
  KEY `idx_login_attempt_ip_time` (`ip_address`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Hitungan permintaan, untuk membatasi pendaftaran, kode password, dan pembayaran.
CREATE TABLE IF NOT EXISTS `api_rate_limits` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `bucket_key` CHAR(64) NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_rate_bucket_time` (`bucket_key`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Daftar izin untuk tiap peran.
CREATE TABLE IF NOT EXISTS `role_permissions` (
  `role` ENUM('customer', 'technician', 'admin', 'manager') NOT NULL,
  `permission_key` VARCHAR(100) NOT NULL,
  `is_allowed` TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (`role`, `permission_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 2. Layanan, area, dan teknisi
-- ====================================================================

-- Jenis layanan beserta biaya dasar, lama pengerjaan, dan masa garansi.
CREATE TABLE IF NOT EXISTS `service_categories` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `slug` VARCHAR(80) NOT NULL UNIQUE,
  `name` VARCHAR(120) NOT NULL,
  `description` VARCHAR(500) NOT NULL DEFAULT '',
  `base_fee` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `default_duration_minutes` SMALLINT UNSIGNED NOT NULL DEFAULT 120,
  `warranty_months` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Area yang dilayani, lengkap dengan jam dan hari buka.
CREATE TABLE IF NOT EXISTS `service_areas` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(120) NOT NULL UNIQUE,
  `radius_km` SMALLINT UNSIGNED NOT NULL DEFAULT 10,
  `travel_fee` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `opening_time` TIME NOT NULL DEFAULT '08:00:00',
  `closing_time` TIME NOT NULL DEFAULT '17:00:00',
  `operating_days` VARCHAR(100) NOT NULL DEFAULT 'Senin,Selasa,Rabu,Kamis,Jumat,Sabtu',
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Data tambahan untuk akun teknisi.
CREATE TABLE IF NOT EXISTS `technician_profiles` (
  `user_id` INT UNSIGNED PRIMARY KEY,
  `service_area` VARCHAR(120) NOT NULL,
  `phone` VARCHAR(30) NULL,
  `is_available` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT `fk_technician_profile_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Jenis layanan yang dikuasai tiap teknisi.
CREATE TABLE IF NOT EXISTS `technician_skills` (
  `technician_id` INT UNSIGNED NOT NULL,
  `category_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`technician_id`, `category_id`),
  CONSTRAINT `fk_technician_skill_user` FOREIGN KEY (`technician_id`)
    REFERENCES `technician_profiles` (`user_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_technician_skill_category` FOREIGN KEY (`category_id`)
    REFERENCES `service_categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 3. Suku cadang dan stok
-- ====================================================================

-- Suku cadang, harga, sisa stok, dan batas stok menipis.
CREATE TABLE IF NOT EXISTS `parts` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `sku` VARCHAR(60) NOT NULL UNIQUE,
  `name` VARCHAR(150) NOT NULL,
  `description` VARCHAR(500) NOT NULL DEFAULT '',
  `stock_quantity` INT UNSIGNED NOT NULL DEFAULT 0,
  `unit_price` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `minimum_stock` INT UNSIGNED NOT NULL DEFAULT 3
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pemasok suku cadang.
CREATE TABLE IF NOT EXISTS `suppliers` (
  `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(150) NOT NULL,
  `phone` VARCHAR(30) NOT NULL DEFAULT '',
  `email` VARCHAR(150) NOT NULL DEFAULT '',
  `address` VARCHAR(500) NOT NULL DEFAULT '',
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Riwayat stok masuk, keluar, kembali, dan penyesuaian.
CREATE TABLE IF NOT EXISTS `stock_transactions` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `part_id` INT UNSIGNED NOT NULL,
  `supplier_id` INT UNSIGNED NULL,
  `actor_id` INT UNSIGNED NULL,
  `type` ENUM('in', 'out', 'adjustment', 'return') NOT NULL,
  `quantity` INT UNSIGNED NOT NULL,
  `unit_cost` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `reference` VARCHAR(150) NOT NULL DEFAULT '',
  `notes` VARCHAR(500) NOT NULL DEFAULT '',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_stock_part_created` (`part_id`, `created_at`),
  CONSTRAINT `fk_stock_part` FOREIGN KEY (`part_id`)
    REFERENCES `parts` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_stock_supplier` FOREIGN KEY (`supplier_id`)
    REFERENCES `suppliers` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_stock_actor` FOREIGN KEY (`actor_id`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 4. Data pelanggan
-- ====================================================================

-- Alamat yang disimpan pelanggan.
CREATE TABLE IF NOT EXISTS `customer_addresses` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `label` VARCHAR(60) NOT NULL,
  `recipient_name` VARCHAR(100) NOT NULL,
  `phone` VARCHAR(30) NOT NULL,
  `address` VARCHAR(500) NOT NULL,
  `area` VARCHAR(120) NOT NULL DEFAULT '',
  `latitude` DECIMAL(10,7) NULL,
  `longitude` DECIMAL(10,7) NULL,
  `is_default` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_customer_address_default` (`customer_id`, `is_default`),
  CONSTRAINT `fk_customer_address_user` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Perangkat milik pelanggan, misalnya AC atau kulkas di rumahnya.
CREATE TABLE IF NOT EXISTS `customer_assets` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `name` VARCHAR(160) NOT NULL,
  `category_id` INT UNSIGNED NULL,
  `brand` VARCHAR(120) NOT NULL DEFAULT '',
  `model` VARCHAR(120) NOT NULL DEFAULT '',
  `serial_number` VARCHAR(160) NOT NULL DEFAULT '',
  `installed_at` DATE NULL,
  `next_service_at` DATE NULL,
  `notes` VARCHAR(500) NOT NULL DEFAULT '',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  KEY `idx_assets_customer_service` (`customer_id`, `next_service_at`),
  CONSTRAINT `fk_asset_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_asset_category` FOREIGN KEY (`category_id`)
    REFERENCES `service_categories` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 5. Pesanan servis
-- ====================================================================

-- Pesanan dari pelanggan, dari dikirim sampai selesai atau dibatalkan.
CREATE TABLE IF NOT EXISTS `service_requests` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `technician_id` INT UNSIGNED NULL,
  `category_id` INT UNSIGNED NOT NULL,
  `asset_id` BIGINT UNSIGNED NULL,
  `device_name` VARCHAR(160) NOT NULL,
  `issue_description` TEXT NOT NULL,
  `service_address` VARCHAR(500) NOT NULL,
  `service_area` VARCHAR(120) NOT NULL,
  `requested_at` DATETIME NOT NULL,
  `duration_minutes` SMALLINT UNSIGNED NOT NULL DEFAULT 120,
  `status` ENUM('requested', 'assigned', 'in_progress', 'waiting_approval', 'completed', 'cancelled')
    NOT NULL DEFAULT 'requested',
  `estimate_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `voucher_code` VARCHAR(40) NULL,
  `discount_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `final_amount` DECIMAL(12,2) UNSIGNED NULL,
  `estimate_approved_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  KEY `idx_requests_customer` (`customer_id`, `created_at`),
  KEY `idx_requests_technician_schedule` (`technician_id`, `requested_at`, `status`),
  KEY `idx_requests_status` (`status`, `requested_at`),
  KEY `idx_requests_updated` (`updated_at`),
  CONSTRAINT `fk_request_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_request_technician` FOREIGN KEY (`technician_id`)
    REFERENCES `technician_profiles` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_request_category` FOREIGN KEY (`category_id`)
    REFERENCES `service_categories` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_request_asset` FOREIGN KEY (`asset_id`)
    REFERENCES `customer_assets` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Riwayat kejadian pada tiap pesanan.
CREATE TABLE IF NOT EXISTS `service_request_events` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `actor_id` INT UNSIGNED NULL,
  `event_type` VARCHAR(60) NOT NULL,
  `description` VARCHAR(500) NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_request_events` (`service_request_id`, `created_at`),
  CONSTRAINT `fk_request_event_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_request_event_actor` FOREIGN KEY (`actor_id`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Usulan ganti jadwal dan jawabannya.
CREATE TABLE IF NOT EXISTS `reschedule_proposals` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `proposed_by` INT UNSIGNED NOT NULL,
  `proposed_at` DATETIME NOT NULL,
  `status` ENUM('pending', 'approved', 'rejected', 'cancelled') NOT NULL DEFAULT 'pending',
  `reason` VARCHAR(500) NOT NULL DEFAULT '',
  `responded_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_reschedule_request_status` (`service_request_id`, `status`),
  CONSTRAINT `fk_reschedule_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_reschedule_user` FOREIGN KEY (`proposed_by`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pengajuan pembatalan dan keputusannya.
CREATE TABLE IF NOT EXISTS `cancellation_requests` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `customer_id` INT UNSIGNED NOT NULL,
  `reason` VARCHAR(500) NOT NULL,
  `refund_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `status` ENUM('pending', 'approved', 'rejected') NOT NULL DEFAULT 'pending',
  `decision_notes` VARCHAR(500) NOT NULL DEFAULT '',
  `decided_by` INT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `decided_at` DATETIME NULL,
  CONSTRAINT `fk_cancellation_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_cancellation_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_cancellation_decider` FOREIGN KEY (`decided_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Catatan pengerjaan teknisi, satu untuk tiap pesanan.
CREATE TABLE IF NOT EXISTS `work_orders` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL UNIQUE,
  `diagnosis` TEXT NULL,
  `work_description` TEXT NULL,
  `technician_notes` TEXT NULL,
  `started_at` DATETIME NULL,
  `completed_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT `fk_work_order_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Suku cadang yang dipakai saat pengerjaan, dengan harga pada saat itu.
CREATE TABLE IF NOT EXISTS `work_order_parts` (
  `work_order_id` BIGINT UNSIGNED NOT NULL,
  `part_id` INT UNSIGNED NOT NULL,
  `quantity` INT UNSIGNED NOT NULL,
  `unit_price` DECIMAL(12,2) UNSIGNED NOT NULL,
  PRIMARY KEY (`work_order_id`, `part_id`),
  CONSTRAINT `fk_work_order_part_order` FOREIGN KEY (`work_order_id`)
    REFERENCES `work_orders` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_work_order_part_part` FOREIGN KEY (`part_id`)
    REFERENCES `parts` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Perjalanan teknisi: status, posisi, dan perkiraan tiba.
CREATE TABLE IF NOT EXISTS `service_tracking` (
  `service_request_id` BIGINT UNSIGNED PRIMARY KEY,
  `status` ENUM('not_started', 'heading', 'arrived', 'working', 'completed') NOT NULL DEFAULT 'not_started',
  `latitude` DECIMAL(10,7) NULL,
  `longitude` DECIMAL(10,7) NULL,
  `eta_minutes` SMALLINT UNSIGNED NULL,
  `note` VARCHAR(500) NULL,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT `fk_tracking_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Obrolan pada tiap pesanan.
CREATE TABLE IF NOT EXISTS `service_messages` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `sender_id` INT UNSIGNED NOT NULL,
  `message` TEXT NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_messages_request` (`service_request_id`, `created_at`),
  CONSTRAINT `fk_message_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_message_sender` FOREIGN KEY (`sender_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Foto kerusakan, hasil perbaikan, bukti bayar, dan tanda tangan.
CREATE TABLE IF NOT EXISTS `service_attachments` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `uploaded_by` INT UNSIGNED NOT NULL,
  `kind` ENUM('damage', 'repair', 'payment', 'signature', 'other') NOT NULL DEFAULT 'other',
  `file_name` VARCHAR(255) NOT NULL,
  `file_path` VARCHAR(255) NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_attachments_request` (`service_request_id`, `created_at`),
  CONSTRAINT `fk_attachment_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_attachment_user` FOREIGN KEY (`uploaded_by`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Penilaian pelanggan setelah servis selesai.
CREATE TABLE IF NOT EXISTS `service_reviews` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL UNIQUE,
  `customer_id` INT UNSIGNED NOT NULL,
  `technician_id` INT UNSIGNED NOT NULL,
  `rating` TINYINT UNSIGNED NOT NULL,
  `review` VARCHAR(1000) NOT NULL DEFAULT '',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_review_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_review_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_review_technician` FOREIGN KEY (`technician_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `chk_review_rating` CHECK (`rating` BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Riwayat servis tiap perangkat pelanggan.
CREATE TABLE IF NOT EXISTS `asset_service_history` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `asset_id` BIGINT UNSIGNED NOT NULL,
  `service_request_id` BIGINT UNSIGNED NULL,
  `performed_at` DATETIME NOT NULL,
  `description` VARCHAR(500) NOT NULL,
  `cost` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_asset_history` (`asset_id`, `performed_at`),
  CONSTRAINT `fk_asset_history_asset` FOREIGN KEY (`asset_id`)
    REFERENCES `customer_assets` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_asset_history_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 6. Pembayaran dan garansi
-- ====================================================================

-- Pembayaran dari pelanggan dan hasil pemeriksaannya.
CREATE TABLE IF NOT EXISTS `payments` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `customer_id` INT UNSIGNED NOT NULL,
  `amount` DECIMAL(12,2) UNSIGNED NOT NULL,
  `method` ENUM('cash', 'bank_transfer', 'qr') NOT NULL,
  `status` ENUM('pending', 'paid', 'rejected', 'refunded') NOT NULL DEFAULT 'pending',
  `reference` VARCHAR(120) NULL,
  `verified_by` INT UNSIGNED NULL,
  `paid_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_payments_request` (`service_request_id`, `created_at`),
  CONSTRAINT `fk_payment_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_payment_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_payment_verifier` FOREIGN KEY (`verified_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Transaksi lewat payment gateway (Midtrans atau Xendit).
CREATE TABLE IF NOT EXISTS `payment_gateway_transactions` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `payment_id` BIGINT UNSIGNED NOT NULL,
  `provider` VARCHAR(60) NOT NULL,
  `gateway_reference` VARCHAR(160) NOT NULL,
  `checkout_url` VARCHAR(1000) NOT NULL DEFAULT '',
  `raw_status` VARCHAR(80) NOT NULL DEFAULT 'pending',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY `uq_gateway_reference` (`gateway_reference`),
  CONSTRAINT `fk_gateway_payment` FOREIGN KEY (`payment_id`)
    REFERENCES `payments` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pengembalian dana.
CREATE TABLE IF NOT EXISTS `refunds` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `payment_id` BIGINT UNSIGNED NULL,
  `cancellation_id` BIGINT UNSIGNED NULL,
  `amount` DECIMAL(12,2) UNSIGNED NOT NULL,
  `method` VARCHAR(60) NOT NULL DEFAULT 'original',
  `reference` VARCHAR(160) NOT NULL DEFAULT '',
  `status` ENUM('pending', 'processed', 'rejected') NOT NULL DEFAULT 'pending',
  `processed_by` INT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_refund_payment` FOREIGN KEY (`payment_id`)
    REFERENCES `payments` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_refund_cancellation` FOREIGN KEY (`cancellation_id`)
    REFERENCES `cancellation_requests` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_refund_processor` FOREIGN KEY (`processed_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Garansi yang terbit setelah servis selesai.
CREATE TABLE IF NOT EXISTS `warranties` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL UNIQUE,
  `starts_at` DATE NOT NULL,
  `ends_at` DATE NOT NULL,
  `terms` VARCHAR(500) NOT NULL DEFAULT 'Garansi berlaku untuk pekerjaan dan sparepart yang tercatat.',
  `status` ENUM('active', 'expired', 'claimed', 'void') NOT NULL DEFAULT 'active',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_warranty_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Klaim garansi dan keputusannya.
CREATE TABLE IF NOT EXISTS `warranty_claims` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `warranty_id` BIGINT UNSIGNED NOT NULL,
  `customer_id` INT UNSIGNED NOT NULL,
  `description` TEXT NOT NULL,
  `status` ENUM('pending', 'approved', 'rejected', 'resolved') NOT NULL DEFAULT 'pending',
  `decision_notes` VARCHAR(500) NULL,
  `decided_by` INT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `decided_at` DATETIME NULL,
  KEY `idx_warranty_claims` (`warranty_id`, `created_at`),
  CONSTRAINT `fk_warranty_claim_warranty` FOREIGN KEY (`warranty_id`)
    REFERENCES `warranties` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_warranty_claim_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_warranty_claim_decider` FOREIGN KEY (`decided_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 7. Voucher, poin, kode ajakan, dan perawatan rutin
-- ====================================================================

-- Voucher potongan harga, termasuk yang berasal dari penukaran poin.
CREATE TABLE IF NOT EXISTS `promo_vouchers` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `code` VARCHAR(40) NOT NULL UNIQUE,
  `name` VARCHAR(160) NOT NULL,
  `description` VARCHAR(500) NOT NULL DEFAULT '',
  `discount_type` ENUM('fixed', 'percent') NOT NULL DEFAULT 'fixed',
  `discount_value` DECIMAL(12,2) UNSIGNED NOT NULL,
  `minimum_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `usage_limit` INT UNSIGNED NULL,
  `used_count` INT UNSIGNED NOT NULL DEFAULT 0,
  `starts_at` DATETIME NULL,
  `expires_at` DATETIME NULL,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Voucher yang sudah dipakai pada pesanan.
CREATE TABLE IF NOT EXISTS `voucher_usages` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `voucher_id` BIGINT UNSIGNED NOT NULL,
  `customer_id` INT UNSIGNED NOT NULL,
  `service_request_id` BIGINT UNSIGNED NULL,
  `discount_amount` DECIMAL(12,2) UNSIGNED NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_voucher_usage_customer` (`customer_id`, `created_at`),
  CONSTRAINT `fk_voucher_usage_voucher` FOREIGN KEY (`voucher_id`)
    REFERENCES `promo_vouchers` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_voucher_usage_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_voucher_usage_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Saldo poin tiap pelanggan.
CREATE TABLE IF NOT EXISTS `loyalty_accounts` (
  `customer_id` INT UNSIGNED PRIMARY KEY,
  `points` INT UNSIGNED NOT NULL DEFAULT 0,
  `lifetime_points` INT UNSIGNED NOT NULL DEFAULT 0,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT `fk_loyalty_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Riwayat poin yang didapat dan ditukar.
CREATE TABLE IF NOT EXISTS `loyalty_transactions` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `points` INT NOT NULL,
  `reason` VARCHAR(160) NOT NULL,
  `service_request_id` BIGINT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_loyalty_customer` (`customer_id`, `created_at`),
  CONSTRAINT `fk_loyalty_tx_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_loyalty_tx_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Kode ajakan milik tiap pelanggan.
CREATE TABLE IF NOT EXISTS `referral_codes` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL UNIQUE,
  `code` VARCHAR(40) NOT NULL UNIQUE,
  `reward_points` INT UNSIGNED NOT NULL DEFAULT 100,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_referral_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pelanggan yang memakai kode ajakan orang lain.
CREATE TABLE IF NOT EXISTS `referral_usages` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `referral_code_id` BIGINT UNSIGNED NOT NULL,
  `new_customer_id` INT UNSIGNED NOT NULL UNIQUE,
  `status` ENUM('pending', 'rewarded', 'cancelled') NOT NULL DEFAULT 'pending',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_referral_usage_code` FOREIGN KEY (`referral_code_id`)
    REFERENCES `referral_codes` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_referral_usage_customer` FOREIGN KEY (`new_customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Jadwal perawatan rutin yang dibuat pelanggan.
CREATE TABLE IF NOT EXISTS `maintenance_subscriptions` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `asset_id` BIGINT UNSIGNED NULL,
  `name` VARCHAR(160) NOT NULL,
  `plan_type` VARCHAR(60) NOT NULL DEFAULT 'monthly',
  `price` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `next_service_at` DATE NULL,
  `status` ENUM('active', 'paused', 'cancelled') NOT NULL DEFAULT 'active',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_subscription_customer` FOREIGN KEY (`customer_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_subscription_asset` FOREIGN KEY (`asset_id`)
    REFERENCES `customer_assets` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 8. Jadwal kerja teknisi
-- ====================================================================

-- Absen masuk dan pulang teknisi, beserta posisinya.
CREATE TABLE IF NOT EXISTS `technician_attendance` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `technician_id` INT UNSIGNED NOT NULL,
  `checkin_at` DATETIME NULL,
  `checkout_at` DATETIME NULL,
  `checkin_latitude` DECIMAL(10,7) NULL,
  `checkin_longitude` DECIMAL(10,7) NULL,
  `checkout_latitude` DECIMAL(10,7) NULL,
  `checkout_longitude` DECIMAL(10,7) NULL,
  `status` ENUM('present', 'leave', 'absent') NOT NULL DEFAULT 'present',
  `notes` VARCHAR(500) NOT NULL DEFAULT '',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_attendance_technician_date` (`technician_id`, `created_at`),
  CONSTRAINT `fk_attendance_technician` FOREIGN KEY (`technician_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Shift kerja: nama, jam, dan hari.
CREATE TABLE IF NOT EXISTS `technician_shifts` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(80) NOT NULL,
  `starts_at` TIME NOT NULL,
  `ends_at` TIME NOT NULL,
  `days_json` JSON NOT NULL,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pembagian shift ke teknisi per tanggal.
CREATE TABLE IF NOT EXISTS `technician_shift_assignments` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `shift_id` BIGINT UNSIGNED NOT NULL,
  `technician_id` INT UNSIGNED NOT NULL,
  `work_date` DATE NOT NULL,
  `status` ENUM('scheduled', 'leave', 'cancelled', 'completed') NOT NULL DEFAULT 'scheduled',
  UNIQUE KEY `uq_shift_assignment` (`technician_id`, `work_date`),
  CONSTRAINT `fk_shift_assignment_shift` FOREIGN KEY (`shift_id`)
    REFERENCES `technician_shifts` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_shift_assignment_tech` FOREIGN KEY (`technician_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Urutan kunjungan teknisi per tanggal.
CREATE TABLE IF NOT EXISTS `technician_routes` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `technician_id` INT UNSIGNED NOT NULL,
  `route_date` DATE NOT NULL,
  `sequence_json` JSON NOT NULL,
  `optimized_distance_km` DECIMAL(8,2) UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY `uq_technician_route_date` (`technician_id`, `route_date`),
  CONSTRAINT `fk_route_technician` FOREIGN KEY (`technician_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 9. Notifikasi dan sinkronisasi
-- ====================================================================

-- Notifikasi yang tampil di dalam aplikasi.
CREATE TABLE IF NOT EXISTS `service_notifications` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` INT UNSIGNED NOT NULL,
  `service_request_id` BIGINT UNSIGNED NULL,
  `type` VARCHAR(30) NOT NULL DEFAULT 'general',
  `title` VARCHAR(160) NOT NULL,
  `message` VARCHAR(500) NOT NULL,
  `is_read` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_notifications_user` (`user_id`, `is_read`, `created_at`),
  CONSTRAINT `fk_notification_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_notification_request` FOREIGN KEY (`service_request_id`)
    REFERENCES `service_requests` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- HP yang didaftarkan untuk notifikasi push (Firebase).
CREATE TABLE IF NOT EXISTS `push_devices` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` INT UNSIGNED NOT NULL,
  `token` VARCHAR(500) NOT NULL,
  `platform` VARCHAR(30) NOT NULL DEFAULT 'unknown',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY `uq_push_user_token` (`user_id`, `token`),
  KEY `idx_push_token` (`token`(191)),
  CONSTRAINT `fk_push_device_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Perubahan yang dikirim aplikasi setelah sempat offline.
CREATE TABLE IF NOT EXISTS `offline_mutations` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` INT UNSIGNED NOT NULL,
  `client_mutation_id` VARCHAR(100) NOT NULL,
  `endpoint` VARCHAR(255) NOT NULL,
  `payload_json` JSON NOT NULL,
  `status` ENUM('pending', 'synced', 'failed') NOT NULL DEFAULT 'pending',
  `error_message` VARCHAR(500) NOT NULL DEFAULT '',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY `uq_offline_mutation` (`user_id`, `client_mutation_id`),
  CONSTRAINT `fk_offline_mutation_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 10. Catatan sistem
-- ====================================================================

-- Catatan tindakan penting di sistem.
CREATE TABLE IF NOT EXISTS `audit_logs` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `actor_id` INT UNSIGNED NULL,
  `action` VARCHAR(100) NOT NULL,
  `entity_type` VARCHAR(100) NOT NULL,
  `entity_id` VARCHAR(100) NULL,
  `details_json` JSON NULL,
  `ip_address` VARCHAR(45) NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_audit_action_date` (`action`, `created_at`),
  CONSTRAINT `fk_audit_actor` FOREIGN KEY (`actor_id`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Riwayat pembuatan cadangan database.
CREATE TABLE IF NOT EXISTS `backup_jobs` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `triggered_by` INT UNSIGNED NULL,
  `status` ENUM('pending', 'completed', 'failed') NOT NULL DEFAULT 'pending',
  `file_path` VARCHAR(255) NOT NULL DEFAULT '',
  `error_message` VARCHAR(500) NOT NULL DEFAULT '',
  `started_at` DATETIME NULL,
  `completed_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_backup_trigger` FOREIGN KEY (`triggered_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ====================================================================
-- 11. Data awal
-- ====================================================================

INSERT IGNORE INTO `service_categories`
  (`slug`, `name`, `description`, `base_fee`, `default_duration_minutes`, `warranty_months`)
VALUES
  ('servis-ac', 'Servis AC', 'Pembersihan, pemeriksaan, dan perawatan AC rumah.', 150000, 120, 1),
  ('perbaikan-ac', 'Perbaikan AC', 'Diagnosis dan perbaikan kerusakan unit AC.', 200000, 150, 3),
  ('kulkas', 'Perbaikan kulkas', 'Pemeriksaan dan perbaikan kulkas rumah tangga.', 175000, 150, 3),
  ('mesin-cuci', 'Servis mesin cuci', 'Pemeriksaan dan perbaikan mesin cuci.', 150000, 120, 3),
  ('elektronik-rumah', 'Perbaikan elektronik rumah', 'Servis perangkat elektronik rumah tangga lainnya.', 125000, 120, 1);

INSERT IGNORE INTO `parts`
  (`sku`, `name`, `description`, `stock_quantity`, `unit_price`)
VALUES
  ('AC-FILTER-01', 'Filter AC universal', 'Filter udara pengganti untuk unit AC rumah.', 12, 85000),
  ('AC-CAP-01', 'Kapasitor AC 35 uF', 'Kapasitor pengganti kompresor AC.', 8, 175000),
  ('AC-DRAIN-01', 'Selang pembuangan AC', 'Selang pembuangan air kondensasi.', 15, 35000),
  ('RF-RELAY-01', 'Relay starter kulkas', 'Relay starter untuk kulkas rumah tangga.', 6, 125000),
  ('WM-HOSE-01', 'Selang mesin cuci', 'Selang inlet/outlet mesin cuci universal.', 10, 55000);

INSERT IGNORE INTO `role_permissions` (`role`, `permission_key`) VALUES
  ('customer', 'profile.manage'),
  ('customer', 'address.manage'),
  ('customer', 'voucher.use'),
  ('customer', 'loyalty.view'),
  ('customer', 'subscription.manage'),
  ('customer', 'cancellation.request'),
  ('technician', 'attendance.manage'),
  ('technician', 'route.view'),
  ('technician', 'shift.view'),
  ('admin', 'staff.manage'),
  ('admin', 'route.manage'),
  ('admin', 'cancellation.manage'),
  ('admin', 'voucher.manage'),
  ('admin', 'shift.manage'),
  ('admin', 'audit.view'),
  ('admin', 'backup.manage'),
  ('manager', 'audit.view'),
  ('manager', 'reports.view'),
  ('manager', 'cancellation.manage'),
  ('manager', 'route.manage');
