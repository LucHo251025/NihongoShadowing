-- ============================================================
-- Migration: Tạo bảng pronunciation_attempts để lưu kết quả chấm Shadowing
-- (điểm và các từ đọc sai, không lưu bản ghi âm)
-- Máy chủ tự tạo bảng này khi khởi động; chỉ cần chạy tay nếu tắt create_all.
-- ============================================================

CREATE TABLE IF NOT EXISTS pronunciation_attempts (
    id           INT          NOT NULL AUTO_INCREMENT,
    owner        VARCHAR(64)  NOT NULL COMMENT 'SHA-256 của tài khoản Firebase',
    segment_id   INT          NULL,
    sentence     TEXT         NOT NULL,
    accuracy     INT          NOT NULL,
    fluency      INT          NOT NULL,
    prosody      INT          NOT NULL,
    wrong_words  JSON         NOT NULL,
    created_at   DATETIME     NOT NULL COMMENT 'Giờ UTC',

    PRIMARY KEY (id),
    KEY ix_pronunciation_owner_created (owner, created_at),
    FOREIGN KEY (segment_id) REFERENCES shadowing_segments (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
