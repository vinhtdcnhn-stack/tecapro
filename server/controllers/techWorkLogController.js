import { pool } from '../db.js'
import { TECH_WORK_DEPT_ID, userIsHeadOrDeputy, userCanViewTask } from '../middleware/techWorkAccess.js'

// ──────────────────────────────────────────────────────────────────────────────
// Nhật ký công việc hằng ngày (tech_work_log) + báo cáo năng lực (capacity).
// Năng lực tính theo GIỜ CÔNG: tổng giờ, ngày ghi, giờ TB/ngày, việc chạm tới,
// việc hoàn thành trong kỳ, tỷ lệ sử dụng = tổng giờ / (8 × số ngày công).
// Gác quyền ở route (isDeptMember đọc/ghi của mình · isLogOwner sửa/xóa).
// ──────────────────────────────────────────────────────────────────────────────

const DONE = 'Hoàn thành'

// Buổi làm hợp lệ và quy đổi giờ công (mỗi buổi = 4 giờ).
const SHIFT_KEYS = ['dem_truoc', 'sang', 'chieu', 'toi']
const SHIFT_LABELS = { dem_truoc: 'Đêm hôm trước', sang: 'Sáng', chieu: 'Chiều', toi: 'Buổi tối' }
const SHIFT_HOURS = 4

// Chuẩn hóa danh sách buổi từ client: lọc giá trị hợp lệ, bỏ trùng, giữ thứ tự chuẩn.
function parseShifts(v) {
  const set = new Set(Array.isArray(v) ? v : [])
  return SHIFT_KEYS.filter(k => set.has(k))
}

// Chặn ghi 2 việc khác nhau vào cùng một khung giờ trong ngày.
// Trả về message lỗi nếu trùng, ngược lại null. excludeId: bỏ qua chính dòng đang sửa.
async function shiftClashError(userId, logDate, shifts, excludeId = null) {
  if (!shifts.length) return null
  const { rows } = await pool.query(
    `SELECT shifts FROM tech_work_log
      WHERE user_id = $1 AND log_date = $2 AND shifts && $3::text[]
        AND ($4::bigint IS NULL OR id <> $4)`,
    [userId, logDate, shifts, excludeId],
  )
  if (!rows.length) return null
  const taken = new Set(rows.flatMap(r => r.shifts || []))
  const dup = shifts.filter(s => taken.has(s)).map(s => SHIFT_LABELS[s] || s)
  return `Khung giờ "${dup.join(', ')}" trong ngày đã có nhật ký khác. `
       + 'Nhiều việc trong cùng một buổi phải ghi chung vào một mô tả công việc.'
}

// Nhật ký chỉ được gắn vào việc mình xem được — nếu không, gắn bừa một id rồi đọc lại nhật ký
// sẽ lộ tên việc của người khác. Trả về message lỗi hoặc null.
async function taskLinkError(user, taskId) {
  if (!taskId) return null
  if (/^\d+$/.test(String(taskId)) && await userCanViewTask(user, taskId)) return null
  return 'Công việc liên quan không tồn tại hoặc không phải việc của bạn.'
}

// Mặc định khoảng ngày = tháng hiện tại nếu thiếu tham số.
function range(req) {
  const today = new Date()
  const firstOfMonth = new Date(today.getFullYear(), today.getMonth(), 1)
  const iso = (d) => d.toISOString().slice(0, 10)
  const from = /^\d{4}-\d{2}-\d{2}$/.test(req.query.from || '') ? req.query.from : iso(firstOfMonth)
  const to = /^\d{4}-\d{2}-\d{2}$/.test(req.query.to || '') ? req.query.to : iso(today)
  return { from, to }
}

// GET /tech-work/logs?user_id=&from=&to=
// Thành viên thường chỉ xem nhật ký của chính mình; head/deputy/admin xem ai cũng được.
export async function getLogs(req, res) {
  const { from, to } = range(req)
  try {
    const canSeeOthers = await userIsHeadOrDeputy(req.user.id, req.user.role)
    const requested = parseInt(req.query.user_id)
    const targetUser = (canSeeOthers && requested) ? requested : req.user.id

    const { rows } = await pool.query(
      `SELECT l.id, l.user_id, u.full_name AS user_name, l.log_date, l.task_id,
              t.title AS task_title, l.description, l.effort_hours, l.shifts,
              l.created_at, l.updated_at
         FROM tech_work_log l
         LEFT JOIN app_user u ON u.id = l.user_id
         LEFT JOIN tech_work_task t ON t.id = l.task_id
        WHERE l.user_id = $1 AND l.log_date BETWEEN $2 AND $3
        ORDER BY l.log_date DESC, l.created_at DESC`,
      [targetUser, from, to],
    )
    res.json(rows)
  } catch (err) {
    console.error('techWork getLogs:', err)
    res.status(500).json({ error: 'Không thể tải nhật ký công việc.' })
  }
}

// POST /tech-work/logs  { log_date, task_id?, description, shifts[] }
// Luôn ghi cho chính người đăng nhập. effort_hours = số buổi × 4 (tính ở server).
export async function addLog(req, res) {
  const b = req.body || {}
  const description = b.description?.trim()
  if (!/^\d{4}-\d{2}-\d{2}$/.test(b.log_date || '')) return res.status(400).json({ error: 'Ngày không hợp lệ.' })
  if (!description) return res.status(400).json({ error: 'Mô tả công việc không được để trống.' })
  const shifts = parseShifts(b.shifts)
  try {
    const linkErr = await taskLinkError(req.user, b.task_id)
    if (linkErr) return res.status(403).json({ error: linkErr })
    const clash = await shiftClashError(req.user.id, b.log_date, shifts)
    if (clash) return res.status(409).json({ error: clash })
    const { rows } = await pool.query(
      `INSERT INTO tech_work_log (user_id, log_date, task_id, description, shifts, effort_hours)
       VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
      [req.user.id, b.log_date, b.task_id || null, description, shifts, shifts.length * SHIFT_HOURS],
    )
    res.status(201).json(rows[0])
  } catch (err) {
    console.error('techWork addLog:', err)
    res.status(500).json({ error: 'Không thể lưu nhật ký.' })
  }
}

// PUT /tech-work/logs/:id  { log_date?, task_id?, description?, shifts? } — isLogOwner gác.
export async function updateLog(req, res) {
  const id = parseInt(req.params.id)
  const b = req.body || {}
  const description = b.description?.trim()
  if (b.log_date !== undefined && !/^\d{4}-\d{2}-\d{2}$/.test(b.log_date || '')) {
    return res.status(400).json({ error: 'Ngày không hợp lệ.' })
  }
  if (b.description !== undefined && !description) {
    return res.status(400).json({ error: 'Mô tả công việc không được để trống.' })
  }
  // shifts gửi lên thì cập nhật cả buổi lẫn giờ công; không gửi thì giữ nguyên.
  const shifts = b.shifts !== undefined ? parseShifts(b.shifts) : null
  try {
    // Nhật ký cũ gắn việc nay không còn quyền xem: giữ nguyên liên kết thì vẫn cho lưu.
    if (b.task_id) {
      const { rows: old } = await pool.query('SELECT task_id FROM tech_work_log WHERE id = $1', [id])
      if (String(old[0]?.task_id) !== String(b.task_id)) {
        const linkErr = await taskLinkError(req.user, b.task_id)
        if (linkErr) return res.status(403).json({ error: linkErr })
      }
    }
    if (shifts) {
      // Ngày hiệu lực: ưu tiên ngày mới gửi lên, không có thì lấy ngày hiện tại của dòng.
      let logDate = b.log_date
      if (!logDate) {
        const cur = await pool.query('SELECT log_date FROM tech_work_log WHERE id = $1', [id])
        logDate = cur.rows[0]?.log_date
      }
      const clash = await shiftClashError(req.user.id, logDate, shifts, id)
      if (clash) return res.status(409).json({ error: clash })
    }
    const { rows } = await pool.query(
      `UPDATE tech_work_log SET
         log_date     = COALESCE($2, log_date),
         task_id      = $3,
         description  = COALESCE($4, description),
         shifts       = COALESCE($5, shifts),
         effort_hours = COALESCE($6, effort_hours),
         updated_at   = now()
       WHERE id = $1 RETURNING *`,
      [id, b.log_date || null, b.task_id || null, description || null,
       shifts, shifts !== null ? shifts.length * SHIFT_HOURS : null],
    )
    if (!rows.length) return res.status(404).json({ error: 'Không tìm thấy nhật ký.' })
    res.json(rows[0])
  } catch (err) {
    console.error('techWork updateLog:', err)
    res.status(500).json({ error: 'Không thể cập nhật nhật ký.' })
  }
}

// DELETE /tech-work/logs/:id — isLogOwner gác.
export async function deleteLog(req, res) {
  try {
    const { rowCount } = await pool.query('DELETE FROM tech_work_log WHERE id = $1', [parseInt(req.params.id)])
    if (!rowCount) return res.status(404).json({ error: 'Không tìm thấy nhật ký.' })
    res.json({ success: true })
  } catch (err) {
    console.error('techWork deleteLog:', err)
    res.status(500).json({ error: 'Không thể xóa nhật ký.' })
  }
}

// GET /tech-work/capacity?from=&to=&team_id=
// Head/deputy/admin: tất cả (lọc theo team nếu có). Thành viên: chỉ chính mình.
export async function getCapacity(req, res) {
  const { from, to } = range(req)
  // Nhóm presale/postsale suy từ vị trí (app_user_position), không quản lý riêng.
  const segment = ['PRESALE', 'POSTSALE'].includes(req.query.segment) ? req.query.segment : null
  try {
    const canSeeAll = await userIsHeadOrDeputy(req.user.id, req.user.role)
    const onlyUser = canSeeAll ? null : req.user.id

    const { rows } = await pool.query(
      `WITH wd AS (
         SELECT count(*)::int AS days
           FROM generate_series($1::date, $2::date, interval '1 day') d
          WHERE extract(isodow FROM d) < 6
       ),
       roster AS (
         SELECT u.id AS user_id, u.full_name,
                NULLIF(concat_ws(', ',
                  MAX(CASE WHEN p.code = 'PRESALE'  THEN 'Presale'  END),
                  MAX(CASE WHEN p.code = 'POSTSALE' THEN 'Postsale' END)
                ), '') AS team_name
           FROM app_user u
           LEFT JOIN app_user_position up ON up.user_id = u.id
           LEFT JOIN position p ON p.id = up.position_id AND p.code IN ('PRESALE', 'POSTSALE')
          WHERE u.department_id = $3 AND u.is_active IS NOT FALSE
            AND ($5::int IS NULL OR u.id = $5)
          GROUP BY u.id, u.full_name
         HAVING $4::text IS NULL OR bool_or(p.code = $4)
       ),
       logs AS (
         SELECT user_id,
                SUM(effort_hours) AS total_hours,
                COUNT(DISTINCT log_date) AS days_logged,
                COUNT(DISTINCT task_id) FILTER (WHERE task_id IS NOT NULL) AS tasks_touched
           FROM tech_work_log
          WHERE log_date BETWEEN $1 AND $2
          GROUP BY user_id
       ),
       done AS (
         SELECT a.assignee_id AS user_id, COUNT(DISTINCT t.id) AS completed_tasks
           FROM tech_work_task t
           JOIN tech_work_assignment a ON a.task_id = t.id AND a.is_active
          WHERE t.status = $6 AND t.completed_at::date BETWEEN $1 AND $2
          GROUP BY a.assignee_id
       )
       SELECT r.user_id, r.full_name, r.team_name,
              COALESCE(l.total_hours, 0)::numeric AS total_hours,
              COALESCE(l.days_logged, 0)::int     AS days_logged,
              COALESCE(l.tasks_touched, 0)::int   AS tasks_touched,
              COALESCE(d.completed_tasks, 0)::int AS completed_tasks,
              (SELECT days FROM wd)               AS working_days
         FROM roster r
         LEFT JOIN logs l ON l.user_id = r.user_id
         LEFT JOIN done d ON d.user_id = r.user_id
        ORDER BY COALESCE(l.total_hours, 0) DESC, r.full_name`,
      [from, to, TECH_WORK_DEPT_ID, segment, onlyUser, DONE],
    )

    const result = rows.map(r => {
      const totalHours = Number(r.total_hours)
      const daysLogged = Number(r.days_logged)
      const workingDays = Number(r.working_days)
      const capacityHours = workingDays * 8
      return {
        ...r,
        total_hours: totalHours,
        avg_hours_per_day: daysLogged ? Math.round((totalHours / daysLogged) * 10) / 10 : 0,
        utilization: capacityHours ? Math.round((totalHours / capacityHours) * 1000) / 10 : 0,
      }
    })
    res.json({ from, to, working_days: rows[0]?.working_days ?? 0, rows: result })
  } catch (err) {
    console.error('techWork getCapacity:', err)
    res.status(500).json({ error: 'Không thể tính báo cáo năng lực.' })
  }
}
