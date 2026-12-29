import path from 'path'
import fs from 'fs'
import { fileURLToPath } from 'url'
import { pool } from '../db.js'
import { DEPT_KT_CO_DIEN, userIsHeadOrDeputy, ownTaskSql } from '../middleware/deptWorkAccess.js'
import { userName, assigneeIds } from '../services/deptWorkNotify.js'
import { notifyAction, notifyInfo } from '../services/notify.js'
import { BASE_SELECT } from './deptWorkSelect.js'
import { deptTaskLink } from '../services/notifyLinks.js'
import { normalizeAssignees, syncAssignees } from '../services/deptWorkAssignees.js'
import { bumpLive } from '../services/eventBus.js'
import { invalidateUserDashboards, invalidateDashboardsForDeptWorkTask } from '../services/cacheKeys.js'
import { vnToday, parseStartDate, parseTaskCode, dateOrderError } from '../utils/deptWorkFields.js'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const TASK_UPLOAD_ROOT = path.resolve(__dirname, '..', 'uploads', 'dept-work-tasks')

// ──────────────────────────────────────────────────────────────────────────────
// CRUD việc của phòng + người nhận (n-n) + nhóm trưởng.
// Luật tạo: trưởng/phó phòng (hoặc admin) giao tự do; nhân viên thường chỉ tạo được
// việc nguồn khách hàng và TỰ NHẬN (là nhóm trưởng), không giao cho người khác.
// ──────────────────────────────────────────────────────────────────────────────

const STATUSES = new Set(['Chờ xử lý', 'Đang thực hiện', 'Hoàn thành', 'Hủy'])
const PRIORITIES = new Set(['Thấp', 'Bình thường', 'Cao', 'Khẩn'])


// Gắn unread_count (số mục dòng thời gian chưa đọc) cho viewer vào từng việc.
// Chỉ tính cho việc viewer "liên quan" (người tạo / đang được giao / trưởng phó),
// và chỉ mục do người khác đăng sau mốc đã đọc của viewer.
async function attachUnread(rows, userId, userRole) {
  if (!rows.length) return rows
  const ids = rows.map(r => Number(r.id))
  const isHead = await userIsHeadOrDeputy(userId, userRole)
  const { rows: counts } = await pool.query(
    `SELECT e.task_id, COUNT(*)::int AS unread
       FROM dept_work_entry e
       JOIN dept_work_task t ON t.id = e.task_id
       LEFT JOIN dept_work_task_read r ON r.task_id = e.task_id AND r.user_id = $1
      WHERE e.task_id = ANY($2::bigint[])
        AND e.author_id <> $1
        AND e.created_at > COALESCE(r.last_read_at, 'epoch'::timestamptz)
        AND ( $3
              OR t.created_by = $1
              OR EXISTS (SELECT 1 FROM dept_work_assignment a
                          WHERE a.task_id = e.task_id AND a.is_active AND a.assignee_id = $1) )
      GROUP BY e.task_id`,
    [userId, ids, isHead],
  )
  const map = new Map(counts.map(c => [String(c.task_id), c.unread]))
  for (const r of rows) r.unread_count = map.get(String(r.id)) || 0
  return rows
}

export async function getTasks(req, res) {
  try {
    const where = ['t.department_id = $1']
    const params = [DEPT_KT_CO_DIEN]
    const add = (cond, val) => { params.push(val); where.push(cond.replace('$$', `$${params.length}`)) }

    // Nhân viên chỉ nhận việc của mình; trưởng/phó ban + admin nhận việc cả ban.
    if (!await userIsHeadOrDeputy(req.user.id, req.user.role)) {
      params.push(req.user.id)
      where.push(ownTaskSql(`$${params.length}`))
    }
    if (req.query.team_id)   add('t.team_id = $$', parseInt(req.query.team_id))
    if (req.query.status)    add('t.status = $$', String(req.query.status))
    if (req.query.escalated === 'true') where.push('t.escalated')
    const assignee = req.query.mine === 'true' ? req.user.id
      : (req.query.assignee_id ? parseInt(req.query.assignee_id) : null)
    if (assignee) {
      add('EXISTS (SELECT 1 FROM dept_work_assignment a WHERE a.task_id = t.id AND a.is_active AND a.assignee_id = $$)', assignee)
    }

    const { rows } = await pool.query(
      `${BASE_SELECT} WHERE ${where.join(' AND ')}
        ORDER BY t.escalated DESC, t.due_date NULLS LAST, t.id DESC`,
      params,
    )
    await attachUnread(rows, req.user.id, req.user.role)
    res.json(rows)
  } catch (err) {
    console.error('deptWork getTasks:', err)
    res.status(500).json({ error: 'Không thể tải danh sách công việc.' })
  }
}

export async function getTask(req, res) {
  try {
    const { rows } = await pool.query(`${BASE_SELECT} WHERE t.id = $1`, [parseInt(req.params.id)])
    if (!rows.length) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    await attachUnread(rows, req.user.id, req.user.role)
    res.json(rows[0])
  } catch (err) {
    console.error('deptWork getTask:', err)
    res.status(500).json({ error: 'Không thể tải công việc.' })
  }
}

export async function createTask(req, res) {
  const b = req.body || {}
  if (!b.title?.trim()) return res.status(400).json({ error: 'Tên công việc không được để trống.' })

  const priority = PRIORITIES.has(b.priority) ? b.priority : 'Bình thường'
  const status = STATUSES.has(b.status) ? b.status : 'Chờ xử lý'

  const start = parseStartDate(b.start_date)
  const code = parseTaskCode(b.task_code)
  if (start.error || code.error) return res.status(400).json({ error: start.error || code.error })
  // App cũ không gửi ngày bắt đầu → hôm nay (hoặc bằng thời hạn nếu thời hạn đã qua).
  const today = vnToday()
  const startDate = start.value ?? (b.due_date && b.due_date < today ? b.due_date : today)
  const orderErr = dateOrderError(startDate, b.due_date)
  if (orderErr) return res.status(400).json({ error: orderErr })

  // Áp luật theo vai trò người tạo.
  const isHead = await userIsHeadOrDeputy(req.user.id, req.user.role)
  let origin, assignees
  if (isHead) {
    origin = b.origin === 'customer' ? 'customer' : 'internal'
    assignees = normalizeAssignees(b.assignees, null)
  } else {
    origin = 'customer'                                   // NV chỉ tạo việc khách hàng
    assignees = normalizeAssignees(null, req.user.id)     // tự nhận, là nhóm trưởng
  }

  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    const ins = await client.query(
      `INSERT INTO dept_work_task
         (department_id, team_id, title, description, instructions, priority, due_date,
          status, created_by, origin, customer_name, customer_contact, start_date, task_code)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14) RETURNING id`,
      [DEPT_KT_CO_DIEN, b.team_id || null, b.title.trim(), b.description?.trim() || null,
       b.instructions?.trim() || null, priority, b.due_date || null, status, req.user.id,
       origin, b.customer_name?.trim() || null, b.customer_contact?.trim() || null,
       startDate, code.value ?? null],
    )
    const taskId = ins.rows[0].id
    for (const a of assignees) {
      await client.query(
        `INSERT INTO dept_work_assignment (task_id, assignee_id, assigned_by, is_lead, instructions, accept_state)
         VALUES ($1,$2,$3,$4,$5,'accepted')`,
        [taskId, a.user_id, req.user.id, a.is_lead, a.instructions],
      )
    }
    await client.query('COMMIT')
    const full = await pool.query(`${BASE_SELECT} WHERE t.id = $1`, [taskId])
    res.status(201).json(full.rows[0])

    // Báo người được giao (trừ chính người tạo nếu tự nhận).
    const recipients = assignees.map(a => a.user_id).filter(uid => uid !== req.user.id)
    if (recipients.length) {
      const actor = await userName(req.user.id)
      notifyAction(recipients, `${actor} giao cho bạn công việc mới:\n${b.title.trim()}`, { link: deptTaskLink(taskId) })
    }
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {})
    console.error('deptWork createTask:', err)
    res.status(500).json({ error: 'Không thể tạo công việc.' })
  } finally {
    client.release()
  }
}

export async function updateTask(req, res) {
  const id = parseInt(req.params.id)
  const b = req.body || {}
  if (!b.title?.trim()) return res.status(400).json({ error: 'Tên công việc không được để trống.' })
  const priority = PRIORITIES.has(b.priority) ? b.priority : 'Bình thường'
  const start = parseStartDate(b.start_date)
  const code = parseTaskCode(b.task_code)
  if (start.error || code.error) return res.status(400).json({ error: start.error || code.error })
  let client
  try {
    // Lấy trạng thái + người tạo cũ để so sánh và báo người liên quan.
    const prev = await pool.query('SELECT status, created_by, start_date, due_date, task_code FROM dept_work_task WHERE id = $1', [id])
    if (!prev.rows.length) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    const { status: oldStatus, created_by: createdBy } = prev.rows[0]
    // Trường client KHÔNG gửi thì giữ giá trị cũ: form sửa không gửi `status` (trước đây bị
    // đưa về "Chờ xử lý" + mất ngày hoàn thành), app cũ không gửi start_date/task_code.
    const status = STATUSES.has(b.status) ? b.status : oldStatus
    const startDate = start.value ?? prev.rows[0].start_date
    const taskCode = code.value === undefined ? prev.rows[0].task_code : code.value
    // Chỉ kiểm khi có đổi ngày — việc cũ có ngày bắt đầu lấy tạm từ ngày tạo có thể sau thời hạn.
    if (startDate !== prev.rows[0].start_date || (b.due_date || null) !== prev.rows[0].due_date) {
      const orderErr = dateOrderError(startDate, b.due_date)
      if (orderErr) return res.status(400).json({ error: orderErr })
    }

    // $8::varchar trong CASE để tránh lỗi 42P08 (suy kiểu text vs varchar khi dùng lại $8).
    client = await pool.connect()
    await client.query('BEGIN')
    const { rows } = await client.query(
      `UPDATE dept_work_task SET
         title = $1, description = $2, instructions = $3, priority = $4, due_date = $5,
         team_id = $6, origin = $7, status = $8,
         customer_name = $9, customer_contact = $10,
         completed_at = CASE WHEN $8::varchar = 'Hoàn thành' THEN COALESCE(completed_at, now()) ELSE NULL END,
         completion_pending = completion_pending AND $8::varchar = 'Hoàn thành',
         start_date = $12, task_code = $13,
         updated_at = now()
       WHERE id = $11 RETURNING id`,
      [b.title.trim(), b.description?.trim() || null, b.instructions?.trim() || null, priority,
       b.due_date || null, b.team_id || null, b.origin === 'customer' ? 'customer' : 'internal',
       status, b.customer_name?.trim() || null, b.customer_contact?.trim() || null, id,
       startDate, taskCode],
    )
    if (!rows.length) {
      await client.query('ROLLBACK')
      return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    }
    // Không gửi `assignees` = giữ nguyên người nhận; mảng rỗng = bỏ hết người nhận.
    const { added, removed } = Array.isArray(b.assignees)
      ? await syncAssignees(client, id, normalizeAssignees(b.assignees, null), req.user.id)
      : { added: [], removed: [] }
    await client.query('COMMIT')
    const full = await pool.query(`${BASE_SELECT} WHERE t.id = $1`, [id])
    res.json(full.rows[0])

    // Đổi hạn/tên/người nhận → làm mới dashboard; người vừa bị bỏ không còn trong danh sách giao
    // của việc nên phải làm mới riêng.
    invalidateDashboardsForDeptWorkTask(id)
    removed.forEach(uid => invalidateUserDashboards(uid))
    if (added.length || removed.length) bumpLive('dept-work')

    // Người mới được giao và người bị bỏ nhận tin riêng; người còn lại + người tạo nhận tin cập nhật.
    const others = (ids) => [...new Set(ids)].filter(uid => uid && uid !== req.user.id)
    const actor = await userName(req.user.id)
    const newcomers = others(added), dropped = others(removed)
    if (newcomers.length) {
      notifyAction(newcomers, `${actor} giao cho bạn công việc:\n${b.title.trim()}`, { link: deptTaskLink(id) })
    }
    if (dropped.length) {
      notifyInfo(dropped, `${actor} đã bỏ bạn khỏi danh sách người nhận công việc:\n${b.title.trim()}`, { link: deptTaskLink() })
    }
    const recipients = others([...await assigneeIds(id), createdBy])
      .filter(uid => !newcomers.includes(uid) && !dropped.includes(uid))
    if (recipients.length) {
      const changed = oldStatus !== status ? `\n${oldStatus} → ${status}` : ''
      notifyInfo(recipients, `${actor} đã cập nhật công việc:\n${b.title.trim()}${changed}`, { link: deptTaskLink(id) })
    }
  } catch (err) {
    await client?.query('ROLLBACK').catch(() => {})
    console.error('deptWork updateTask:', err)
    if (!res.headersSent) res.status(500).json({ error: 'Không thể cập nhật công việc.' })
  } finally {
    client?.release()
  }
}

export async function deleteTask(req, res) {
  const id = parseInt(req.params.id)
  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    // Lấy tiêu đề + người được giao TRƯỚC khi xóa để còn báo cho họ.
    const meta = await client.query('SELECT title FROM dept_work_task WHERE id = $1', [id])
    const recipients = (await assigneeIds(id)).filter(uid => uid && uid !== req.user.id)
    // Nhật ký trỏ tới việc (FK không cascade) → gỡ liên kết trước khi xóa việc.
    await client.query('UPDATE dept_work_log SET task_id = NULL WHERE task_id = $1', [id])
    const { rowCount } = await client.query('DELETE FROM dept_work_task WHERE id = $1', [id])
    await client.query('COMMIT')
    if (!rowCount) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    // Dọn thư mục tệp đính kèm của việc (DB cascade xóa bản ghi nhưng không xóa file trên đĩa).
    const dir = path.join(TASK_UPLOAD_ROOT, String(id))
    if (dir.startsWith(TASK_UPLOAD_ROOT + path.sep) && fs.existsSync(dir)) {
      fs.rmSync(dir, { recursive: true, force: true })
    }
    res.json({ success: true })

    // Báo người được giao (trừ người xóa) rằng việc đã bị xóa.
    if (recipients.length && meta.rows.length) {
      const actor = await userName(req.user.id)
      notifyInfo(recipients, `${actor} đã xóa công việc:\n${meta.rows[0].title}`, { link: deptTaskLink() })
    }
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {})
    console.error('deptWork deleteTask:', err)
    res.status(500).json({ error: 'Không thể xóa công việc.' })
  } finally {
    client.release()
  }
}
