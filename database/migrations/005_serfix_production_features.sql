USE `serfix_db`;

ALTER TABLE `users`
  ADD COLUMN `phone` VARCHAR(30) NULL AFTER `email`,
  ADD COLUMN `emergency_phone` VARCHAR(30) NULL AFTER `phone`,
  ADD COLUMN `two_factor_enabled` TINYINT(1) NOT NULL DEFAULT 0 AFTER `emergency_phone`,
  ADD COLUMN `two_factor_secret` VARCHAR(64) NULL AFTER `two_factor_enabled`;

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
  CONSTRAINT `fk_customer_address_user` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `promo_vouchers` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `code` VARCHAR(40) NOT NULL UNIQUE,
  `name` VARCHAR(160) NOT NULL,
  `description` VARCHAR(500) NOT NULL DEFAULT '',
  `discount_type` ENUM('fixed','percent') NOT NULL DEFAULT 'fixed',
  `discount_value` DECIMAL(12,2) UNSIGNED NOT NULL,
  `minimum_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `usage_limit` INT UNSIGNED NULL,
  `used_count` INT UNSIGNED NOT NULL DEFAULT 0,
  `starts_at` DATETIME NULL,
  `expires_at` DATETIME NULL,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `voucher_usages` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `voucher_id` BIGINT UNSIGNED NOT NULL,
  `customer_id` INT UNSIGNED NOT NULL,
  `service_request_id` BIGINT UNSIGNED NULL,
  `discount_amount` DECIMAL(12,2) UNSIGNED NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_voucher_usage_customer` (`customer_id`, `created_at`),
  CONSTRAINT `fk_voucher_usage_voucher` FOREIGN KEY (`voucher_id`) REFERENCES `promo_vouchers` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_voucher_usage_customer` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_voucher_usage_request` FOREIGN KEY (`service_request_id`) REFERENCES `service_requests` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `loyalty_accounts` (
  `customer_id` INT UNSIGNED PRIMARY KEY,
  `points` INT UNSIGNED NOT NULL DEFAULT 0,
  `lifetime_points` INT UNSIGNED NOT NULL DEFAULT 0,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT `fk_loyalty_customer` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `loyalty_transactions` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `points` INT NOT NULL,
  `reason` VARCHAR(160) NOT NULL,
  `service_request_id` BIGINT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_loyalty_customer` (`customer_id`, `created_at`),
  CONSTRAINT `fk_loyalty_tx_customer` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_loyalty_tx_request` FOREIGN KEY (`service_request_id`) REFERENCES `service_requests` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `referral_codes` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL UNIQUE,
  `code` VARCHAR(40) NOT NULL UNIQUE,
  `reward_points` INT UNSIGNED NOT NULL DEFAULT 100,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_referral_customer` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `referral_usages` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `referral_code_id` BIGINT UNSIGNED NOT NULL,
  `new_customer_id` INT UNSIGNED NOT NULL UNIQUE,
  `status` ENUM('pending','rewarded','cancelled') NOT NULL DEFAULT 'pending',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_referral_usage_code` FOREIGN KEY (`referral_code_id`) REFERENCES `referral_codes` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_referral_usage_customer` FOREIGN KEY (`new_customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `maintenance_subscriptions` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `customer_id` INT UNSIGNED NOT NULL,
  `asset_id` BIGINT UNSIGNED NULL,
  `name` VARCHAR(160) NOT NULL,
  `plan_type` VARCHAR(60) NOT NULL DEFAULT 'monthly',
  `price` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `next_service_at` DATE NULL,
  `status` ENUM('active','paused','cancelled') NOT NULL DEFAULT 'active',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_subscription_customer` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_subscription_asset` FOREIGN KEY (`asset_id`) REFERENCES `customer_assets` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `cancellation_requests` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `service_request_id` BIGINT UNSIGNED NOT NULL,
  `customer_id` INT UNSIGNED NOT NULL,
  `reason` VARCHAR(500) NOT NULL,
  `refund_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0,
  `status` ENUM('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  `decision_notes` VARCHAR(500) NOT NULL DEFAULT '',
  `decided_by` INT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `decided_at` DATETIME NULL,
  CONSTRAINT `fk_cancellation_request` FOREIGN KEY (`service_request_id`) REFERENCES `service_requests` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_cancellation_customer` FOREIGN KEY (`customer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_cancellation_decider` FOREIGN KEY (`decided_by`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `refunds` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `payment_id` BIGINT UNSIGNED NULL,
  `cancellation_id` BIGINT UNSIGNED NULL,
  `amount` DECIMAL(12,2) UNSIGNED NOT NULL,
  `method` VARCHAR(60) NOT NULL DEFAULT 'original',
  `reference` VARCHAR(160) NOT NULL DEFAULT '',
  `status` ENUM('pending','processed','rejected') NOT NULL DEFAULT 'pending',
  `processed_by` INT UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_refund_payment` FOREIGN KEY (`payment_id`) REFERENCES `payments` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_refund_cancellation` FOREIGN KEY (`cancellation_id`) REFERENCES `cancellation_requests` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_refund_processor` FOREIGN KEY (`processed_by`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `technician_routes` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `technician_id` INT UNSIGNED NOT NULL,
  `route_date` DATE NOT NULL,
  `sequence_json` JSON NOT NULL,
  `optimized_distance_km` DECIMAL(8,2) UNSIGNED NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY `uq_technician_route_date` (`technician_id`, `route_date`),
  CONSTRAINT `fk_route_technician` FOREIGN KEY (`technician_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `technician_attendance` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `technician_id` INT UNSIGNED NOT NULL,
  `checkin_at` DATETIME NULL,
  `checkout_at` DATETIME NULL,
  `checkin_latitude` DECIMAL(10,7) NULL,
  `checkin_longitude` DECIMAL(10,7) NULL,
  `checkout_latitude` DECIMAL(10,7) NULL,
  `checkout_longitude` DECIMAL(10,7) NULL,
  `status` ENUM('present','leave','absent') NOT NULL DEFAULT 'present',
  `notes` VARCHAR(500) NOT NULL DEFAULT '',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_attendance_technician_date` (`technician_id`, `created_at`),
  CONSTRAINT `fk_attendance_technician` FOREIGN KEY (`technician_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `technician_shifts` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(80) NOT NULL,
  `starts_at` TIME NOT NULL,
  `ends_at` TIME NOT NULL,
  `days_json` JSON NOT NULL,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `technician_shift_assignments` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `shift_id` BIGINT UNSIGNED NOT NULL,
  `technician_id` INT UNSIGNED NOT NULL,
  `work_date` DATE NOT NULL,
  `status` ENUM('scheduled','leave','cancelled','completed') NOT NULL DEFAULT 'scheduled',
  UNIQUE KEY `uq_shift_assignment` (`technician_id`, `work_date`),
  CONSTRAINT `fk_shift_assignment_shift` FOREIGN KEY (`shift_id`) REFERENCES `technician_shifts` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_shift_assignment_tech` FOREIGN KEY (`technician_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `role_permissions` (
  `role` ENUM('customer','technician','admin','manager') NOT NULL,
  `permission_key` VARCHAR(100) NOT NULL,
  `is_allowed` TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (`role`, `permission_key`)
) ENGINE=InnoDB;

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
  CONSTRAINT `fk_audit_actor` FOREIGN KEY (`actor_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `backup_jobs` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `triggered_by` INT UNSIGNED NULL,
  `status` ENUM('pending','completed','failed') NOT NULL DEFAULT 'pending',
  `file_path` VARCHAR(255) NOT NULL DEFAULT '',
  `error_message` VARCHAR(500) NOT NULL DEFAULT '',
  `started_at` DATETIME NULL,
  `completed_at` DATETIME NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT `fk_backup_trigger` FOREIGN KEY (`triggered_by`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `login_attempts` (
  `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `email` VARCHAR(150) NOT NULL,
  `ip_address` VARCHAR(45) NOT NULL,
  `successful` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY `idx_login_attempt_email_time` (`email`, `created_at`),
  KEY `idx_login_attempt_ip_time` (`ip_address`, `created_at`)
) ENGINE=InnoDB;

INSERT IGNORE INTO `role_permissions` (`role`, `permission_key`) VALUES
('customer','profile.manage'), ('customer','address.manage'), ('customer','voucher.use'),
('customer','loyalty.view'), ('customer','subscription.manage'), ('customer','cancellation.request'),
('technician','attendance.manage'), ('technician','route.view'), ('technician','shift.view'),
('admin','staff.manage'), ('admin','route.manage'), ('admin','cancellation.manage'),
('admin','voucher.manage'), ('admin','shift.manage'), ('admin','audit.view'),
('admin','backup.manage'), ('manager','audit.view'), ('manager','reports.view'),
('manager','cancellation.manage'), ('manager','route.manage');
