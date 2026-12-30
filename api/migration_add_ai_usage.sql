-- ============================================================
-- Migration: Tạo bảng ai_usage để đếm lượt dùng AI mỗi ngày của từng người
-- Máy chủ tự tạo bảng này khi khởi động; chỉ cần chạy tay nếu tắt create_all.
-- ============================================================

CREATE TABLE IF NOT EXISTS ai_usage (
    account  VARCHAR(64) NOT NULL COMMENT 'SHA-256 của tài khoản Firebase',
    day      DATE        NOT NULL COMMENT 'Ngày theo giờ Việt Nam',
    kind     VARCHAR(20) NOT NULL COMMENT 'chat, speech, youtube_check, subtitles, voice',
    used     INT         NOT NULL,

    PRIMARY KEY (account, day, kind)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
