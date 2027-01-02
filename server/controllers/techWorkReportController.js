import { pool } from '../db.js'
import { TECH_WORK_DEPT_ID, userIsHeadOrDeputy, ownTaskSql } from '../middleware/techWorkAccess.js'
import { parseStartDate } from '../utils/techWorkFields.js'

// GET /tech-work/report-entries?from=yyyy-mm-dd&to=yyyy-mm-dd
// Các mục "Báo cáo" đăng trong kỳ (giờ VN, tính cả hai đầu) của những việc người gọi xem được —
// cột "Báo cáo trong kỳ" của trang Báo cáo. Danh sách việc lấy từ GET /tech-work/tasks.
// KHÔNG ghi mốc đã đọc: xem báo cáo tổng hợp không thay cho việc mở từng việc.
export async function getReportEntries(req, res) {
  const from = parseStartDate(req.query.from ?? '').value
  const to = parseStartDate(req.query.to ?? '').value
  if (!from || !to || from > to) return res.status(400).json({ error: 'Khoảng ngày không hợp lệ.' })
  try {
    const params = [TECH_WORK_DEPT_ID, from, to]
    let own = ''
    if (!await userIsHeadOrDeputy(req.user.id, req.user.role)) {
      params.push(req.user.id)
      own = `AND ${ownTaskSql('$4')}`
    }
    const { rows } = await pool.query(
      `SELECT e.id, e.task_id, e.content, e.created_at, au.full_name AS author_name
         FROM tech_work_entry e
         JOIN tech_work_task t ON t.id = e.task_id
         LEFT JOIN app_user au ON au.id = e.author_id
        WHERE t.department_id = $1 AND e.entry_type = 'report'
          AND e.created_at >= ($2::date)::timestamp AT TIME ZONE 'Asia/Ho_Chi_Minh'
          AND e.created_at <  ($3::date + 1)::timestamp AT TIME ZONE 'Asia/Ho_Chi_Minh'
          ${own}
        ORDER BY e.created_at, e.id`,
      params)
    res.json(rows)
  } catch (err) {
    console.error('techWork getReportEntries:', err)
    res.status(500).json({ error: 'Không thể tải nội dung báo cáo.' })
  }
}
