-- 114_tech_work_module.sql — Module Công việc cho BAN KỸ THUẬT (phòng id 8).
--
-- Bản sao ĐỘC LẬP của module Công việc ban Dự án & chuyển giao công nghệ (dept_work_*): bảng,
-- API (/tech-work), giao diện và quyền (module.techwork.view) đều riêng, nên chỉnh một ban không
-- ảnh hưởng ban kia. Cấu trúc = dept_work_* sau migration 113, bỏ bảng cũ dept_work_issue
-- (đã thay bằng dòng thời gian).
--
-- ÁP TRƯỚC KHI CHẠY SERVER MỚI, cả local lẫn VPS. Idempotent.

BEGIN;

CREATE TABLE IF NOT EXISTS tech_work_team (
  id            bigserial PRIMARY KEY,
  department_id integer NOT NULL REFERENCES department(id),
  code          varchar(20) NOT NULL,
  name          varchar(100) NOT NULL,
  sort_order    integer DEFAULT 0,
  created_at    timestamptz DEFAULT now(),
  UNIQUE (department_id, code)
);

CREATE TABLE IF NOT EXISTS tech_work_task (
  id                       bigserial PRIMARY KEY,
  department_id            integer NOT NULL REFERENCES department(id),
  team_id                  bigint REFERENCES tech_work_team(id),
  parent_id                bigint REFERENCES tech_work_task(id),   -- cha → con → cháu, tối đa 3 cấp
  task_code                varchar(100),
  title                    varchar(500) NOT NULL,
  description              text,
  instructions             text,
  priority                 varchar(20) NOT NULL DEFAULT 'Bình thường',
  start_date               date NOT NULL DEFAULT (now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date,
  due_date                 date,
  status                   varchar(30) NOT NULL DEFAULT 'Chờ xử lý',
  created_by               integer NOT NULL REFERENCES app_user(id),
  completed_at             timestamptz,
  completion_pending       boolean NOT NULL DEFAULT false,
  completion_requested_by  integer REFERENCES app_user(id),
  completion_requested_at  timestamptz,
  completion_approved_by   integer REFERENCES app_user(id),
  completion_approved_at   timestamptz,
  completion_reject_reason text,
  completion_reject_count  integer NOT NULL DEFAULT 0,
  origin                   varchar(20) NOT NULL DEFAULT 'internal',
  customer_name            varchar(255),
  customer_contact         varchar(255),
  escalated                boolean DEFAULT false,
  escalated_by             integer REFERENCES app_user(id),
  escalated_at             timestamptz,
  escalation_note          text,
  created_at               timestamptz DEFAULT now(),
  updated_at               timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_twt_status ON tech_work_task(status);
CREATE INDEX IF NOT EXISTS idx_twt_due ON tech_work_task(due_date);
CREATE INDEX IF NOT EXISTS idx_twt_team ON tech_work_task(team_id);
CREATE INDEX IF NOT EXISTS idx_twt_escalated ON tech_work_task(escalated);
CREATE INDEX IF NOT EXISTS idx_twt_parent ON tech_work_task(parent_id);
CREATE INDEX IF NOT EXISTS idx_twt_completion_pending ON tech_work_task(completion_pending) WHERE completion_pending;

CREATE TABLE IF NOT EXISTS tech_work_assignment (
  id           bigserial PRIMARY KEY,
  task_id      bigint NOT NULL REFERENCES tech_work_task(id) ON DELETE CASCADE,
  assignee_id  integer NOT NULL REFERENCES app_user(id),
  assigned_by  integer NOT NULL REFERENCES app_user(id),
  is_lead      boolean DEFAULT false,
  instructions text,
  accept_state varchar(12) NOT NULL DEFAULT 'accepted',   -- accepted | pending | rejected
  handoff_from integer REFERENCES app_user(id),
  responded_at timestamptz,
  is_active    boolean DEFAULT true,
  created_at   timestamptz DEFAULT now(),
  updated_at   timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_twa_task ON tech_work_assignment(task_id);
CREATE INDEX IF NOT EXISTS idx_twa_assignee ON tech_work_assignment(assignee_id);
CREATE INDEX IF NOT EXISTS idx_twa_accept ON tech_work_assignment(accept_state);
CREATE UNIQUE INDEX IF NOT EXISTS uq_twa_task_assignee_active ON tech_work_assignment(task_id, assignee_id) WHERE is_active;

CREATE TABLE IF NOT EXISTS tech_work_task_attachment (
  id          bigserial PRIMARY KEY,
  task_id     bigint NOT NULL REFERENCES tech_work_task(id) ON DELETE CASCADE,
  file_name   varchar(255) NOT NULL,
  file_path   varchar(500) NOT NULL,
  file_size   bigint,
  mime_type   varchar(150),
  uploaded_by integer REFERENCES app_user(id),
  created_at  timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_twta_task ON tech_work_task_attachment(task_id);

CREATE TABLE IF NOT EXISTS tech_work_entry (
  id         bigserial PRIMARY KEY,
  task_id    bigint NOT NULL REFERENCES tech_work_task(id) ON DELETE CASCADE,
  entry_type varchar(20) NOT NULL DEFAULT 'discussion',   -- report | directive | decision | discussion
  content    text NOT NULL,
  author_id  integer NOT NULL REFERENCES app_user(id),
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_twe_task ON tech_work_entry(task_id, created_at);

CREATE TABLE IF NOT EXISTS tech_work_entry_image (
  id         bigserial PRIMARY KEY,
  entry_id   bigint NOT NULL REFERENCES tech_work_entry(id) ON DELETE CASCADE,
  file_name  text NOT NULL,
  file_path  text NOT NULL,
  file_size  integer,
  mime_type  varchar(100),
  created_at timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_twei_entry ON tech_work_entry_image(entry_id);

CREATE TABLE IF NOT EXISTS tech_work_task_read (
  task_id      bigint NOT NULL REFERENCES tech_work_task(id) ON DELETE CASCADE,
  user_id      integer NOT NULL REFERENCES app_user(id),
  last_read_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (task_id, user_id)
);

CREATE TABLE IF NOT EXISTS tech_work_log (
  id           bigserial PRIMARY KEY,
  user_id      integer NOT NULL REFERENCES app_user(id),
  log_date     date NOT NULL,
  task_id      bigint REFERENCES tech_work_task(id),
  description  text NOT NULL,
  effort_hours numeric NOT NULL DEFAULT 0,
  shifts       text[] NOT NULL DEFAULT '{}',
  created_at   timestamptz DEFAULT now(),
  updated_at   timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_twl_user_date ON tech_work_log(user_id, log_date);
CREATE INDEX IF NOT EXISTS idx_twl_task ON tech_work_log(task_id);

INSERT INTO tech_work_team (department_id, code, name, sort_order)
VALUES (8, 'PRESALE', 'Presale', 1), (8, 'POSTSALE', 'Postsale', 2)
ON CONFLICT (department_id, code) DO NOTHING;

-- Quyền vào module: danh mục tự đồng bộ từ catalog lúc server khởi động, INSERT ở đây để cấp
-- được ngay cho Ban Kỹ thuật (cấp theo phòng, như phòng 7 với module.deptwork.view).
INSERT INTO permission (key, scope, kind, label, group_label, admin_only, sort_order)
VALUES ('module.techwork.view', 'global', 'global', 'Công việc — Kỹ thuật', 'Vào module', false, 0)
ON CONFLICT (key) DO NOTHING;

INSERT INTO department_permission (department_id, perm_key)
VALUES (8, 'module.techwork.view')
ON CONFLICT DO NOTHING;

COMMIT;
