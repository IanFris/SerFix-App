-- ====================================================================
-- SerFix Migration 006 - Rate limit generik untuk endpoint sensitif
-- (registrasi, OTP reset password, pembuatan pembayaran).
-- ====================================================================
USE `serfix_db`;

CREATE TABLE IF NOT EXISTS `api_rate_limits` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `bucket_key` CHAR(64) NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_rate_bucket_time` (`bucket_key`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
