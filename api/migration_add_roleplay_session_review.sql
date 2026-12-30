-- ============================================================
-- Migration: Tạo bảng roleplay_session_review để lưu nhận xét sau buổi chat
-- (mở lại không phải gọi AI lần nữa)
-- Máy chủ tự tạo bảng này khi khởi động; chỉ cần chạy tay nếu tắt create_all.
-- ============================================================

CREATE TABLE IF NOT EXISTS roleplay_session_review (
    session_id     INT   NOT NULL,
    message_count  INT   NOT NULL COMMENT 'Số tin nhắn lúc nhận xét',
    content        JSON  NOT NULL,

    PRIMARY KEY (session_id),
    FOREIGN KEY (session_id) REFERENCES roleplay_session (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
