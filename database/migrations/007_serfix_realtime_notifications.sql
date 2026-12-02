-- ====================================================================
-- SerFix Migration 007 - Notifikasi real-time
-- * Kategori notifikasi untuk navigasi di aplikasi
-- * Indeks pendukung endpoint sinkronisasi (polling) dan token push
-- ====================================================================
USE `serfix_db`;

ALTER TABLE `service_notifications`
  ADD COLUMN `type` VARCHAR(30) NOT NULL DEFAULT 'general' AFTER `service_request_id`;

ALTER TABLE `service_requests`
  ADD KEY `idx_requests_updated` (`updated_at`);

ALTER TABLE `push_devices`
  ADD KEY `idx_push_token` (`token`(191));
