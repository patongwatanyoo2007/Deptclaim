-- Migration: Add phone column to users and create password_reset_tokens table

ALTER TABLE `users`
  ADD COLUMN `phone` VARCHAR(20) NULL AFTER `email`,
  ADD UNIQUE INDEX `users_phone_key` (`phone`);

CREATE TABLE `password_reset_tokens` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `user_id` INT NOT NULL,
  `code_hash` VARCHAR(64) NOT NULL,
  `channel` VARCHAR(10) NOT NULL,
  `target` VARCHAR(190) NOT NULL,
  `attempts` INT NOT NULL DEFAULT 0,
  `expires_at` DATETIME(0) NOT NULL,
  `used_at` DATETIME(0) NULL,
  `created_at` DATETIME(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),
  PRIMARY KEY (`id`),
  INDEX `pwd_reset_user_created_idx` (`user_id`, `created_at`),
  INDEX `pwd_reset_expires_idx` (`expires_at`),
  CONSTRAINT `fk_pwd_reset_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
