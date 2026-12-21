-- phpMyAdmin SQL Dump
-- Database: `DeptClaim` (ระบบเบิกเงินค่าวัสดุของแผนก)
-- Server version: MySQL 8.0+ / MariaDB 10.4+

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

CREATE DATABASE IF NOT EXISTS `DeptClaim` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE `DeptClaim`;

DROP TABLE IF EXISTS `notifications`;
DROP TABLE IF EXISTS `request_logs`;
DROP TABLE IF EXISTS `request_items`;
DROP TABLE IF EXISTS `requests`;
DROP TABLE IF EXISTS `materials`;
DROP TABLE IF EXISTS `users`;
DROP TABLE IF EXISTS `departments`;

CREATE TABLE `departments` (
  `id` int NOT NULL AUTO_INCREMENT,
  `code` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL,
  `name` varchar(150) COLLATE utf8mb4_unicode_ci NOT NULL,
  `budget_limit` decimal(14,2) NOT NULL DEFAULT '0.00',
  `active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `code` (`code`),
  UNIQUE KEY `name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `materials` (
  `id` int NOT NULL AUTO_INCREMENT,
  `sku` varchar(50) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `name` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL,
  `category` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'วัสดุสำนักงาน',
  `unit` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'ชิ้น',
  `std_price` decimal(12,2) NOT NULL DEFAULT '0.00',
  `active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `sku` (`sku`),
  KEY `materials_category_idx` (`category`,`active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `users` (
  `id` int NOT NULL AUTO_INCREMENT,
  `username` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL,
  `email` varchar(190) COLLATE utf8mb4_unicode_ci NOT NULL,
  `password_hash` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `name` varchar(150) COLLATE utf8mb4_unicode_ci NOT NULL,
  `dept` varchar(150) COLLATE utf8mb4_unicode_ci NOT NULL,
  `avatar_url` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `role` enum('staff','approver','finance','admin') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'staff',
  `active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `email` (`email`),
  UNIQUE KEY `users_username_uq` (`username`),
  KEY `users_dept_idx` (`dept`),
  KEY `users_role_idx` (`role`,`active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `requests` (
  `id` int NOT NULL AUTO_INCREMENT,
  `title` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL,
  `dept` varchar(150) COLLATE utf8mb4_unicode_ci NOT NULL,
  `budget` varchar(150) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `requester_id` int NOT NULL,
  `total` decimal(12,2) NOT NULL DEFAULT '0.00',
  `status` enum('pending','approved','rejected','paid') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending',
  `action_by` int DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `requests_dept_idx` (`dept`),
  KEY `requests_status_idx` (`status`),
  KEY `requests_created_idx` (`created_at`),
  KEY `fk_req_user` (`requester_id`),
  KEY `fk_req_action` (`action_by`),
  CONSTRAINT `fk_req_user` FOREIGN KEY (`requester_id`) REFERENCES `users` (`id`) ON UPDATE CASCADE,
  CONSTRAINT `fk_req_action` FOREIGN KEY (`action_by`) REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `request_items` (
  `id` int NOT NULL AUTO_INCREMENT,
  `request_id` int NOT NULL,
  `name` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL,
  `category` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'อื่นๆ',
  `qty` decimal(12,2) NOT NULL,
  `unit` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'ชิ้น',
  `price` decimal(12,2) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `fk_item_req` (`request_id`),
  CONSTRAINT `fk_item_req` FOREIGN KEY (`request_id`) REFERENCES `requests` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `request_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `request_id` int NOT NULL,
  `user_id` int NOT NULL,
  `from_status` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `to_status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL,
  `note` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `fk_log_req` (`request_id`),
  KEY `fk_log_user` (`user_id`),
  CONSTRAINT `fk_log_req` FOREIGN KEY (`request_id`) REFERENCES `requests` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_log_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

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
  KEY `notifications_recipient_created_idx` (`recipient_id`,`created_at`),
  KEY `notifications_request_idx` (`request_id`),
  CONSTRAINT `fk_notification_user` FOREIGN KEY (`recipient_id`) REFERENCES `users` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_notification_request` FOREIGN KEY (`request_id`) REFERENCES `requests` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO `departments` (`id`, `code`, `name`, `budget_limit`, `active`, `created_at`) VALUES
(1, 'HQ', 'ส่วนกลาง', 100000.00, 1, '2026-12-15 10:30:00'),
(2, 'IT', 'เทคโนโลยีสารสนเทศ', 80000.00, 1, '2026-12-15 10:30:00'),
(3, 'ADM', 'ธุรการและจัดซื้อ', 50000.00, 1, '2026-12-15 10:30:00'),
(4, 'FIN', 'การเงินและบัญชี', 40000.00, 1, '2026-12-15 10:30:00');

INSERT INTO `materials` (`id`, `sku`, `name`, `category`, `unit`, `std_price`, `active`, `created_at`) VALUES
(1, 'MAT-001', 'กระดาษถ่ายเอกสาร A4 80 แกรม', 'วัสดุสำนักงาน', 'รีม', 120.00, 1, '2026-12-15 10:30:00'),
(2, 'MAT-002', 'ปากกาลูกลื่นสีน้ำเงิน 0.5 มม.', 'วัสดุสำนักงาน', 'ด้าม', 12.00, 1, '2026-12-15 10:30:00'),
(3, 'MAT-003', 'แฟ้มเอกสารสันกว้าง 3 นิ้ว', 'วัสดุสำนักงาน', 'แฟ้ม', 45.00, 1, '2026-12-15 10:30:00'),
(4, 'MAT-004', 'หมึกพิมพ์เลเซอร์สีดำ', 'วัสดุคอมพิวเตอร์', 'กล่อง', 1850.00, 1, '2026-12-15 10:30:00'),
(5, 'MAT-005', 'สายแลน CAT6 สำเร็จรูป 5 เมตร', 'วัสดุคอมพิวเตอร์', 'เส้น', 150.00, 1, '2026-12-15 10:30:00'),
(6, 'MAT-OTHER-001', 'วัสดุอื่นๆ (ระบุรายละเอียด)', 'อื่นๆ', 'รายการ', 0.00, 1, '2026-12-15 10:30:00');

-- บัญชีตัวอย่างทั้งหมดใช้รหัสผ่าน password123
INSERT INTO `users` (`id`, `username`, `email`, `password_hash`, `name`, `dept`, `avatar_url`, `role`, `active`, `created_at`) VALUES
(1, 'admin', 'admin@example.com', '$2a$10$lJkm.MgtDWCtBDgIUWc6IeEWgMXUyNJY2/mfPO0W6/2Uqriw2n4/m', 'ผู้ดูแลระบบ', 'ส่วนกลาง', NULL, 'admin', 1, '2026-12-15 10:37:18'),
(2, 'staff', 'staff@example.com', '$2a$10$lJkm.MgtDWCtBDgIUWc6IeEWgMXUyNJY2/mfPO0W6/2Uqriw2n4/m', 'สมชาย ใจดี (พนักงาน)', 'เทคโนโลยีสารสนเทศ', NULL, 'staff', 1, '2026-12-15 10:40:00'),
(3, 'approver', 'approver@example.com', '$2a$10$lJkm.MgtDWCtBDgIUWc6IeEWgMXUyNJY2/mfPO0W6/2Uqriw2n4/m', 'วิชัย บริหาร (หัวหน้าแผนก IT)', 'เทคโนโลยีสารสนเทศ', NULL, 'approver', 1, '2026-12-15 10:40:00'),
(4, 'finance', 'finance@example.com', '$2a$10$lJkm.MgtDWCtBDgIUWc6IeEWgMXUyNJY2/mfPO0W6/2Uqriw2n4/m', 'สุดา การเงิน (ฝ่ายการเงิน)', 'การเงินและบัญชี', NULL, 'finance', 1, '2026-12-15 10:40:00'),
(5, 'superadmin', 'superadmin@example.com', '$2a$10$lJkm.MgtDWCtBDgIUWc6IeEWgMXUyNJY2/mfPO0W6/2Uqriw2n4/m', 'แอดมิน ระบบ (Admin)', 'ส่วนกลาง', NULL, 'admin', 1, '2026-12-15 10:40:00');

INSERT INTO `requests` (`id`, `title`, `dept`, `budget`, `requester_id`, `total`, `status`, `action_by`, `created_at`, `updated_at`) VALUES
(1, 'เบิกอุปกรณ์เครือข่ายและหมึกพิมพ์ประจำเดือน', 'เทคโนโลยีสารสนเทศ', 'งบดำเนินงานประจำปี', 2, 2600.00, 'approved', 3, '2026-12-15 11:00:00', '2026-12-15 11:15:00'),
(2, 'เบิกกระดาษ A4 และเครื่องเขียนสำนักงาน', 'เทคโนโลยีสารสนเทศ', 'งบวัสดุสำนักงาน', 2, 840.00, 'pending', NULL, '2026-12-15 11:30:00', '2026-12-15 11:30:00');

INSERT INTO `request_items` (`id`, `request_id`, `name`, `category`, `qty`, `unit`, `price`) VALUES
(1, 1, 'หมึกพิมพ์เลเซอร์สีดำ', 'วัสดุคอมพิวเตอร์', 1.00, 'กล่อง', 1850.00),
(2, 1, 'สายแลน CAT6 สำเร็จรูป 5 เมตร', 'วัสดุคอมพิวเตอร์', 5.00, 'เส้น', 150.00),
(3, 2, 'กระดาษถ่ายเอกสาร A4 80 แกรม', 'วัสดุสำนักงาน', 5.00, 'รีม', 120.00),
(4, 2, 'ปากกาลูกลื่นสีน้ำเงิน 0.5 มม.', 'วัสดุสำนักงาน', 20.00, 'ด้าม', 12.00);

INSERT INTO `request_logs` (`id`, `request_id`, `user_id`, `from_status`, `to_status`, `note`, `created_at`) VALUES
(1, 1, 2, NULL, 'pending', 'ส่งคำขอเบิกอุปกรณ์เครือข่ายและหมึกพิมพ์', '2026-12-15 11:00:00'),
(2, 1, 3, 'pending', 'approved', 'อนุมัติตามความจำเป็นของแผนก ส่งต่อฝ่ายการเงิน', '2026-12-15 11:15:00'),
(3, 2, 2, NULL, 'pending', 'ส่งคำขอเบิกวัสดุสำนักงานประจำสัปดาห์', '2026-12-15 11:30:00');

COMMIT;
