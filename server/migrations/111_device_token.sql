-- 111_device_token.sql — Token thiết bị cho thông báo đẩy (push) tới app mobile Flutter.
-- Một người có thể đăng nhập nhiều máy → nhiều dòng. Token FCM là duy nhất toàn hệ thống:
-- máy đổi người dùng (đăng xuất A, đăng nhập B) thì dòng được gán lại cho B (UPSERT theo token).
-- Server tự xóa token khi FCM báo UNREGISTERED/không hợp lệ. Chạy lại nhiều lần vô hại.
CREATE TABLE IF NOT EXISTS device_token (
  id           bigserial    PRIMARY KEY,
  user_id      integer      NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  token        text         NOT NULL UNIQUE,
  platform     varchar(16)  NOT NULL CHECK (platform IN ('android', 'ios')),
  app_version  varchar(32),
  device_name  varchar(128),
  created_at   timestamptz  NOT NULL DEFAULT now(),
  last_seen_at timestamptz  NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_device_token_user ON device_token(user_id);
