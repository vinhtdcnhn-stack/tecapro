import path from 'path'
import { pool } from '../db.js'
import { userCanViewTask } from './deptWorkAccess.js'

// Gác việc mở THẲNG tệp của việc phòng qua /uploads (mount sau requireAuth, trước express.static):
//   • /uploads/dept-work-tasks/<taskId>/...    — tệp đính kèm việc
//   • /uploads/dept-work-entries/<entryId>/... — ảnh trong dòng thời gian
// Người xem phải xem được việc chứa tệp. Thư mục khác đi tiếp như cũ.
//
// Chuẩn hóa đường dẫn GIỐNG express.static (giải mã %, gộp "..", "//", "\", hoa/thường trên
// Windows) rồi mới so — so chuỗi thô sẽ bị lách bằng vd /uploads/x/../dept-work-tasks/5/a.pdf.
export async function deptWorkUploads(req, res, next) {
  let clean
  try { clean = path.posix.normalize(decodeURIComponent(req.path).replace(/\\/g, '/')) }
  catch { return res.status(400).json({ error: 'Đường dẫn không hợp lệ.' }) }
  const [dir, id] = clean.split('/').filter(Boolean)
  const kind = String(dir || '').toLowerCase()
  if (kind !== 'dept-work-tasks' && kind !== 'dept-work-entries') return next()
  try {
    if (!/^\d+$/.test(id || '')) return res.status(404).json({ error: 'Not found' })
    let taskId = id
    if (kind === 'dept-work-entries') {
      const { rows } = await pool.query('SELECT task_id FROM dept_work_entry WHERE id = $1', [id])
      if (!rows.length) return res.status(404).json({ error: 'Not found' })
      taskId = rows[0].task_id
    }
    if (await userCanViewTask(req.user, taskId)) return next()
    res.status(403).json({ error: 'Bạn không có quyền xem tệp này.' })
  } catch (err) { next(err) }
}
