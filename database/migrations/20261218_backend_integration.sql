-- Apply once to an existing DeptClaim database; this migration preserves existing records.
USE `DeptClaim`;

ALTER TABLE `users`
  ADD COLUMN `username` varchar(50) COLLATE utf8mb4_unicode_ci NULL AFTER `id`,
  ADD COLUMN `avatar_url` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL AFTER `dept`;

UPDATE `users`
SET `username` = CONCAT(LOWER(SUBSTRING_INDEX(`email`, '@', 1)), '-', `id`)
WHERE `username` IS NULL;

ALTER TABLE `users`
  MODIFY COLUMN `username` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL,
  ADD UNIQUE KEY `users_username_uq` (`username`);

ALTER TABLE `request_items`
  ADD COLUMN `category` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'อื่นๆ' AFTER `name`;

UPDATE `request_items` AS `ri`
JOIN `materials` AS `m` ON `m`.`name` = `ri`.`name`
SET `ri`.`category` = `m`.`category`;

CREATE TABLE `notifications` (
  `id` int NOT NULL AUTO_INCREMENT,
  `recipient_id` int NOT NULL,
  `request_id` int DEFAULT NULL,
  `event_type` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL,
  `title` varchar(150) COLLATE utf8mb4_unicode_ci NOT NULL,
  `body` varchar(500) COLLATE utf8mb4_unicode_ci NOT NULL,
  `read_at` datetime DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `notifications_recipient_created_idx` (`recipient_id`, `created_at`),
  KEY `notifications_request_idx` (`request_id`),
  CONSTRAINT `fk_notification_user` FOREIGN KEY (`recipient_id`) REFERENCES `users` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_notification_request` FOREIGN KEY (`request_id`) REFERENCES `requests` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Category values remain data-driven; this makes "อื่นๆ" available immediately in the catalog.
INSERT INTO `materials` (`sku`, `name`, `category`, `unit`, `std_price`, `active`)
SELECT 'MAT-OTHER-001', 'วัสดุอื่นๆ (ระบุรายละเอียด)', 'อื่นๆ', 'รายการ', 0.00, 1
WHERE NOT EXISTS (
  SELECT 1 FROM `materials` WHERE `sku` = 'MAT-OTHER-001'
);
