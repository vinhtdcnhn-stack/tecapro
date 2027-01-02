import path from 'path'
import fs from 'fs'
import { fileURLToPath } from 'url'
import { pool } from '../db.js'
import { TECH_WORK_DEPT_ID, userIsHeadOrDeputy, ownTaskSql } from '../middleware/techWorkAccess.js'
import { userName, assigneeIds } from '../services/techWorkNotify.js'
import { notifyAction, notifyInfo } from '../services/notify.js'
import { BASE_SELECT } from './techWorkSelect.js'
import { techTaskLink } from '../services/notifyLinks.js'
import { normalizeAssignees, syncAssignees } from '../services/techWorkAssignees.js'
import { bumpLive } from '../services/eventBus.js'
import { invalidateUserDashboards, invalidateDashboardsForTechWorkTask } from '../services/cacheKeys.js'
import {
  lockTree, TreeError, parseParentId, checkParent, assertChildrenDone, reopenAncestors, upperRole, attachUpper,
} from '../services/techWorkTree.js'
import { announceReopened, sendError } from './techWorkStatusController.js'
import { vnToday, parseStartDate, parseTaskCode, dateOrderError } from '../utils/techWorkFields.js'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const TASK_UPLOAD_ROOT = path.resolve(__dirname, '..', 'uploads', 'tech-work-tasks')

// ──────────────────────────────────────────────────────────────────────────────
// CRUD việc của phòng + người nhận (n-n) + nhóm trưởng.
// Luật tạo: trưởng/phó phòng (hoặc admin) giao tự do; nhân viên thường chỉ tạo được
// việc nguồn khách hàng và TỰ NHẬN (là nhóm trưởng), không giao cho người khác.
// VIỆC CON: mọi người nhận việc cha (đã nhận), người tạo việc cha, nhóm trưởng việc cấp trên đều
// tạo được và giao cho bất kỳ ai trong ban. Sửa/xóa/đổi việc cha vẫn chỉ trưởng/phó phòng.
// ──────────────────────────────────────────────────────────────────────────────

const STATUSES = new Set(['Chờ xử lý', 'Đang thực hiện', 'Hoàn thành', 'Hủy'])
const PRIORITIES = new Set(['Thấp', 'Bình thường', 'Cao', 'Khẩn'])

// Nhân viên được thêm việc con vào việc `parent` không (trưởng/phó phòng + admin luôn được).
async function canAddChild(client, parent, userId) {
  if (Number(parent.created_by) === Number(userId)) return true
  const { rows } = await client.query(
    `SELECT 1 FROM tech_work_assignment
      WHERE task_id = $1 AND assignee_id = $2 AND is_active AND accept_state = 'accepted' LIMIT 1`,
    [parent.id, userId])
  return rows.length > 0 || (await upperRole(parent.id, userId)).lead
}

// Người nhận do nhân viên chọn phải là người đang làm việc trong ban.
async function assertDeptMembers(client, userIds) {
  const { rows } = await client.query(
    `SELECT count(*)::int AS n FROM app_user
      WHERE id = ANY($1::int[]) AND department_id = $2 AND is_active IS NOT FALSE`,
    [userIds, TECH_WORK_DEPT_ID])
  if (rows[0].n !== userIds.length) throw new TreeError('Người nhận phải là thành viên đang làm việc của ban.')
}

// Gắn unread_count (số mục dòng thời gian chưa đọc) cho viewer vào từng việc.
// Chỉ tính cho việc viewer "liên quan" (người tạo / đang được giao / trưởng phó),
// và chỉ mục do người khác đăng sau mốc đã đọc của viewer.
async function attachUnread(rows, userId, userRole) {
  if (!rows.length) return rows
  const ids = rows.map(r => Number(r.id))
  const isHead = await userIsHeadOrDeputy(userId, userRole)
  const { rows: counts } = await pool.query(
    `SELECT e.task_id, COUNT(*)::int AS unread
       FROM tech_work_entry e
       JOIN tech_work_task t ON t.id = e.task_id
       LEFT JOIN tech_work_task_read r ON r.task_id = e.task_id AND r.user_id = $1
      WHERE e.task_id = ANY($2::bigint[])
        AND e.author_id <> $1
        AND e.created_at > COALESCE(r.last_read_at, 'epoch'::timestamptz)
        AND ( $3
              OR t.created_by = $1
              OR EXISTS (SELECT 1 FROM tech_work_assignment a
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
    const params = [TECH_WORK_DEPT_ID]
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
      add('EXISTS (SELECT 1 FROM tech_work_assignment a WHERE a.task_id = t.id AND a.is_active AND a.assignee_id = $$)', assignee)
    }

    const { rows } = await pool.query(
      `${BASE_SELECT} WHERE ${where.join(' AND ')}
        ORDER BY t.escalated DESC, t.due_date NULLS LAST, t.id DESC`,
      params,
    )
    await Promise.all([attachUnread(rows, req.user.id, req.user.role), attachUpper(rows, req.user.id)])
    res.json(rows)
  } catch (err) {
    console.error('techWork getTasks:', err)
    res.status(500).json({ error: 'Không thể tải danh sách công việc.' })
  }
}

export async function getTask(req, res) {
  try {
    const { rows } = await pool.query(`${BASE_SELECT} WHERE t.id = $1`, [parseInt(req.params.id)])
    if (!rows.length) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    await Promise.all([attachUnread(rows, req.user.id, req.user.role), attachUpper(rows, req.user.id)])
    res.json(rows[0])
  } catch (err) {
    console.error('techWork getTask:', err)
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
  const isChild = b.parent_id != null && b.parent_id !== ''
  let origin, assignees
  let customerName = b.customer_name?.trim() || null, customerContact = b.customer_contact?.trim() || null
  if (isHead) {
    origin = b.origin === 'customer' ? 'customer' : 'internal'
    assignees = normalizeAssignees(b.assignees, null)
  } else if (isChild) {
    assignees = normalizeAssignees(b.assignees, req.user.id)   // không chọn ai = tự nhận
  } else {
    origin = 'customer'                                   // NV chỉ tạo việc khách hàng
    assignees = normalizeAssignees(null, req.user.id)     // tự nhận, là nhóm trưởng
  }

  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    let parent = null
    if (isChild) {
      await lockTree(client)
      parent = await checkParent(client, {
        parentId: parseParentId(b.parent_id), departmentId: TECH_WORK_DEPT_ID, task: { status },
      })
      if (!isHead) {
        if (!await canAddChild(client, parent, req.user.id)) {
          throw new TreeError('Chỉ người nhận việc cha, người tạo việc cha hoặc trưởng/phó phòng mới được thêm việc con.', 403)
        }
        await assertDeptMembers(client, assignees.map(a => a.user_id))
        // Nguồn việc + khách hàng lấy theo việc cha.
        origin = parent.origin
        customerName = parent.customer_name
        customerContact = parent.customer_contact
      }
    }
    const ins = await client.query(
      `INSERT INTO tech_work_task
         (department_id, team_id, title, description, instructions, priority, due_date,
          status, created_by, origin, customer_name, customer_contact, start_date, task_code,
          parent_id)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15) RETURNING id`,
      [TECH_WORK_DEPT_ID, b.team_id || null, b.title.trim(), b.description?.trim() || null,
       b.instructions?.trim() || null, priority, b.due_date || null, status, req.user.id,
       origin, customerName, customerContact, startDate, code.value ?? null, parent?.id ?? null],
    )
    const taskId = ins.rows[0].id
    for (const a of assignees) {
      await client.query(
        `INSERT INTO tech_work_assignment (task_id, assignee_id, assigned_by, is_lead, instructions, accept_state)
         VALUES ($1,$2,$3,$4,$5,'accepted')`,
        [taskId, a.user_id, req.user.id, a.is_lead, a.instructions],
      )
    }
    await client.query('COMMIT')
    const full = await pool.query(`${BASE_SELECT} WHERE t.id = $1`, [taskId])
    await attachUpper(full.rows, req.user.id)
    res.status(201).json(full.rows[0])

    // Báo người được giao (trừ chính người tạo nếu tự nhận).
    const recipients = assignees.map(a => a.user_id).filter(uid => uid !== req.user.id)
    if (recipients.length) {
      const actor = await userName(req.user.id)
      notifyAction(recipients, `${actor} giao cho bạn công việc mới:\n${b.title.trim()}${parent ? `\n(thuộc việc: ${parent.title})` : ''}`, { link: techTaskLink(taskId) })
    }
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {})
    sendError(res, err, 'createTask', 'Không thể tạo công việc.')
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
    client = await pool.connect()
    await client.query('BEGIN')
    await lockTree(client)
    // Lấy trạng thái + người tạo cũ để so sánh và báo người liên quan.
    const prev = await client.query(
      `SELECT status, completion_pending, created_by, start_date, due_date, task_code, parent_id
         FROM tech_work_task WHERE id = $1`, [id])
    if (!prev.rows.length) throw new TreeError('Không tìm thấy công việc.', 404)
    const { status: oldStatus, created_by: createdBy } = prev.rows[0]
    // Trường client KHÔNG gửi thì giữ giá trị cũ: form sửa không gửi `status` (trước đây bị
    // đưa về "Chờ xử lý" + mất ngày hoàn thành), app cũ không gửi start_date/task_code.
    const status = STATUSES.has(b.status) ? b.status : oldStatus
    const startDate = start.value ?? prev.rows[0].start_date
    const taskCode = code.value === undefined ? prev.rows[0].task_code : code.value
    // Chỉ kiểm khi có đổi ngày — việc cũ có ngày bắt đầu lấy tạm từ ngày tạo có thể sau thời hạn.
    if (startDate !== prev.rows[0].start_date || (b.due_date || null) !== prev.rows[0].due_date) {
      const orderErr = dateOrderError(startDate, b.due_date)
      if (orderErr) throw new TreeError(orderErr)
    }
    // Không gửi parent_id (app cũ, form không đổi việc cha) = giữ nguyên.
    const sentParent = parseParentId(b.parent_id)
    const parentId = sentParent === undefined ? prev.rows[0].parent_id : sentParent
    if (parentId !== null && String(parentId) !== String(prev.rows[0].parent_id)) {
      await checkParent(client, {
        parentId, departmentId: TECH_WORK_DEPT_ID, taskId: id,
        task: { status, completion_pending: prev.rows[0].completion_pending && status === 'Hoàn thành' },
      })
    }
    if (status === 'Hoàn thành' && status !== oldStatus) await assertChildrenDone(client, id)

    // $8::varchar trong CASE để tránh lỗi 42P08 (suy kiểu text vs varchar khi dùng lại $8).
    await client.query(
      `UPDATE tech_work_task SET
         title = $1, description = $2, instructions = $3, priority = $4, due_date = $5,
         team_id = $6, origin = $7, status = $8,
         customer_name = $9, customer_contact = $10,
         completed_at = CASE WHEN $8::varchar = 'Hoàn thành' THEN COALESCE(completed_at, now()) ELSE NULL END,
         completion_pending = completion_pending AND $8::varchar = 'Hoàn thành',
         start_date = $12, task_code = $13, parent_id = $14,
         updated_at = now()
       WHERE id = $11`,
      [b.title.trim(), b.description?.trim() || null, b.instructions?.trim() || null, priority,
       b.due_date || null, b.team_id || null, b.origin === 'customer' ? 'customer' : 'internal',
       status, b.customer_name?.trim() || null, b.customer_contact?.trim() || null, id,
       startDate, taskCode, parentId],
    )
    const reopened = status === oldStatus || status === 'Hoàn thành' || status === 'Hủy'
      ? [] : await reopenAncestors(client, id)
    // Không gửi `assignees` = giữ nguyên người nhận; mảng rỗng = bỏ hết người nhận.
    const { added, removed } = Array.isArray(b.assignees)
      ? await syncAssignees(client, id, normalizeAssignees(b.assignees, null), req.user.id)
      : { added: [], removed: [] }
    await client.query('COMMIT')
    const full = await pool.query(`${BASE_SELECT} WHERE t.id = $1`, [id])
    await attachUpper(full.rows, req.user.id)
    res.json(full.rows[0])
    announceReopened(reopened, b.title.trim(), req.user.id)

    // Đổi hạn/tên/người nhận → làm mới dashboard; người vừa bị bỏ không còn trong danh sách giao
    // của việc nên phải làm mới riêng.
    invalidateDashboardsForTechWorkTask(id)
    removed.forEach(uid => invalidateUserDashboards(uid))
    if (added.length || removed.length) bumpLive('tech-work')

    // Người mới được giao và người bị bỏ nhận tin riêng; người còn lại + người tạo nhận tin cập nhật.
    const others = (ids) => [...new Set(ids)].filter(uid => uid && uid !== req.user.id)
    const actor = await userName(req.user.id)
    const newcomers = others(added), dropped = others(removed)
    if (newcomers.length) {
      notifyAction(newcomers, `${actor} giao cho bạn công việc:\n${b.title.trim()}`, { link: techTaskLink(id) })
    }
    if (dropped.length) {
      notifyInfo(dropped, `${actor} đã bỏ bạn khỏi danh sách người nhận công việc:\n${b.title.trim()}`, { link: techTaskLink() })
    }
    const recipients = others([...await assigneeIds(id), createdBy])
      .filter(uid => !newcomers.includes(uid) && !dropped.includes(uid))
    if (recipients.length) {
      const changed = oldStatus !== status ? `\n${oldStatus} → ${status}` : ''
      notifyInfo(recipients, `${actor} đã cập nhật công việc:\n${b.title.trim()}${changed}`, { link: techTaskLink(id) })
    }
  } catch (err) {
    await client?.query('ROLLBACK').catch(() => {})
    sendError(res, err, 'updateTask', 'Không thể cập nhật công việc.')
  } finally {
    client?.release()
  }
}

export async function deleteTask(req, res) {
  const id = parseInt(req.params.id)
  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    await lockTree(client)
    const kids = await client.query('SELECT count(*)::int AS n FROM tech_work_task WHERE parent_id = $1', [id])
    if (kids.rows[0].n) {
      throw new TreeError(`Công việc này còn ${kids.rows[0].n} việc con. Hãy xóa hoặc chuyển các việc con sang việc khác trước.`)
    }
    // Lấy tiêu đề + người được giao TRƯỚC khi xóa để còn báo cho họ.
    const meta = await client.query('SELECT title FROM tech_work_task WHERE id = $1', [id])
    const recipients = (await assigneeIds(id)).filter(uid => uid && uid !== req.user.id)
    // Nhật ký trỏ tới việc (FK không cascade) → gỡ liên kết trước khi xóa việc.
    await client.query('UPDATE tech_work_log SET task_id = NULL WHERE task_id = $1', [id])
    const { rowCount } = await client.query('DELETE FROM tech_work_task WHERE id = $1', [id])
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
      notifyInfo(recipients, `${actor} đã xóa công việc:\n${meta.rows[0].title}`, { link: techTaskLink() })
    }
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {})
    sendError(res, err, 'deleteTask', 'Không thể xóa công việc.')
  } finally {
    client.release()
  }
}
