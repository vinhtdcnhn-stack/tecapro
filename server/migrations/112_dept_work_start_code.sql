-- 112: Việc phòng (dept_work_task) có NGÀY BẮT ĐẦU và MÃ ĐẦU VIỆC.
--   • start_date: việc cũ lấy tạm ngày tạo (theo giờ VN), Trưởng/Phó ban sửa lại được.
--     Có DEFAULT nên bản server cũ (chưa biết cột này) vẫn chèn được việc mới.
--   • task_code: số gói thầu / mã tự nhập. KHÔNG duy nhất — một gói có thể có nhiều đầu việc.
-- Áp bằng tay qua psql (local + VPS) TRƯỚC khi chạy bản server mới. KHÔNG chạy lại schema.sql.

BEGIN;

ALTER TABLE public.dept_work_task ADD COLUMN IF NOT EXISTS start_date date;
ALTER TABLE public.dept_work_task ADD COLUMN IF NOT EXISTS task_code  varchar(100);

UPDATE public.dept_work_task
   SET start_date = (created_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
 WHERE start_date IS NULL;

ALTER TABLE public.dept_work_task
  ALTER COLUMN start_date SET DEFAULT ((now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date),
  ALTER COLUMN start_date SET NOT NULL;

COMMIT;
