-- 113: Việc phòng (dept_work_task) có VIỆC CON — cây tối đa 3 cấp (cha → con → cháu).
--   • parent_id NULL = việc gốc. Giới hạn 3 cấp + chống vòng lặp do server kiểm
--     (server/services/deptWorkTree.js), không đặt ở DB.
--   • KHÔNG cascade: việc còn việc con thì không xóa được (tránh mất cả cây + tệp mồ côi).
-- Áp bằng tay qua psql (local + VPS) TRƯỚC khi chạy bản server mới. KHÔNG chạy lại schema.sql.

BEGIN;

ALTER TABLE public.dept_work_task
  ADD COLUMN IF NOT EXISTS parent_id bigint REFERENCES public.dept_work_task(id);

CREATE INDEX IF NOT EXISTS idx_dwt_parent ON public.dept_work_task(parent_id);

COMMIT;
