USE `serfix_db`;

ALTER TABLE `service_requests`
  ADD COLUMN `asset_id` BIGINT UNSIGNED NULL AFTER `category_id`,
  ADD COLUMN `voucher_code` VARCHAR(40) NULL AFTER `estimate_amount`,
  ADD COLUMN `discount_amount` DECIMAL(12,2) UNSIGNED NOT NULL DEFAULT 0 AFTER `voucher_code`,
  ADD CONSTRAINT `fk_request_asset` FOREIGN KEY (`asset_id`)
    REFERENCES `customer_assets` (`id`) ON DELETE SET NULL;
