-- ============================================================
-- Migration: Tạo bảng youtube_check_readings để lưu từ đọc sai khi luyện YouTube
-- (câu, từ đọc sai và điểm, không lưu bản ghi âm)
-- Máy chủ tự tạo bảng này khi khởi động; chỉ cần chạy tay nếu tắt create_all.
-- ============================================================

CREATE TABLE IF NOT EXISTS youtube_check_readings (
    account     VARCHAR(64) NOT NULL COMMENT 'SHA-256 của tài khoản Firebase',
    attempt_id  VARCHAR(36) NOT NULL COMMENT 'Lượt kiểm tra trong youtube_check_attempts',
    accuracy    INT         NOT NULL,
    sentences   JSON        NOT NULL,
    created_at  DATETIME    NOT NULL COMMENT 'Giờ UTC',

    PRIMARY KEY (account, attempt_id),
    KEY ix_youtube_readings_account_created (account, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
