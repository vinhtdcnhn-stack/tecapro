import { pool } from '../db.js'
import { TECH_WORK_DEPT_ID } from '../middleware/techWorkAccess.js'
import { notifyHeads, userName } from '../services/techWorkNotify.js'
import { notifyAction, notifyInfo, actionText } from '../services/notify.js'
import { techTaskLink } from '../services/notifyLinks.js'

async function taskTitle(taskId) {
  const { rows } = await pool.query('SELECT title FROM tech_work_task WHERE id = $1', [taskId])
  return rows[0]?.title || 'công việc'
}

// ──────────────────────────────────────────────────────────────────────────────
// Chuyển việc ngang (handoff, cần người nhận chấp nhận) + đẩy việc lên cấp trên (escalation).
// Gác quyền ở route (isAssignmentHolder / isHandoffRecipient / isAssigneeOf / isHeadOrDeputy).
// ──────────────────────────────────────────────────────────────────────────────

async function isDeptMember(userId) {
  const { rows } = await pool.query(
    `SELECT 1 FROM app_user WHERE id = $1 AND department_id = $2 LIMIT 1`,
    [userId, TECH_WORK_DEPT_ID],
  )
  return rows.length > 0
}

// POST /tech-work/assignments/:id/handoff  { to_user_id, note }
// Người đang giữ việc chuyển sang người khác: tạo assignment 'pending' cho người nhận.
// Người giữ cũ VẪN active đến khi người nhận chấp nhận.
export async function handoff(req, res) {
  const assignmentId = parseInt(req.params.id)
  const toUserId = parseInt(req.body?.to_user_id)
  const note = req.body?.note?.trim() || null
  if (!toUserId) return res.status(400).json({ error: 'Vui lòng chọn người nhận.' })
  try {
    const { rows } = await pool.query(
      'SELECT task_id, assignee_id FROM tech_work_assignment WHERE id = $1', [assignmentId])
    if (!rows.length) return res.status(404).json({ error: 'Không tìm thấy lượt giao việc.' })
    const { task_id, assignee_id } = rows[0]
    if (toUserId === assignee_id) return res.status(400).json({ error: 'Không thể chuyển cho chính mình.' })
    if (!(await isDeptMember(toUserId))) return res.status(400).json({ error: 'Người nhận phải thuộc Ban Kỹ thuật.' })

    const ex = await pool.query(
      'SELECT 1 FROM tech_work_assignment WHERE task_id = $1 AND assignee_id = $2 AND is_active LIMIT 1',
      [task_id, toUserId])
    if (ex.rows.length) return res.status(400).json({ error: 'Người này đã là người nhận của việc.' })

    await pool.query(
      `INSERT INTO tech_work_assignment
         (task_id, assignee_id, assigned_by, is_lead, instructions, accept_state, handoff_from)
       VALUES ($1, $2, $3, false, $4, 'pending', $3)`,
      [task_id, toUserId, req.user.id, note],
    )
    res.json({ success: true })

    const actor = await userName(req.user.id)
    notifyAction([toUserId], `${actor} muốn chuyển việc cho bạn:\n${await taskTitle(task_id)}\nVui lòng chấp nhận hoặc từ chối.`, { link: techTaskLink(task_id) })
  } catch (err) {
    console.error('techWork handoff:', err)
    res.status(500).json({ error: 'Không thể chuyển việc.' })
  }
}

// POST /tech-work/assignments/:id/accept — người nhận chấp nhận; vô hiệu hóa người giữ cũ,
// chuyển cờ nhóm trưởng nếu người giữ cũ là nhóm trưởng.
export async function acceptHandoff(req, res) {
  const assignmentId = parseInt(req.params.id)
  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    const { rows } = await client.query(
      'SELECT task_id, handoff_from, assigned_by FROM tech_work_assignment WHERE id = $1', [assignmentId])
    if (!rows.length) { await client.query('ROLLBACK'); return res.status(404).json({ error: 'Không tìm thấy.' }) }
    const { task_id, handoff_from, assigned_by } = rows[0]

    let inheritLead = false
    if (handoff_from) {
      const old = await client.query(
        'SELECT is_lead FROM tech_work_assignment WHERE task_id = $1 AND assignee_id = $2 AND is_active LIMIT 1',
        [task_id, handoff_from])
      inheritLead = old.rows[0]?.is_lead || false
      await client.query(
        'UPDATE tech_work_assignment SET is_active = false, updated_at = now() WHERE task_id = $1 AND assignee_id = $2 AND is_active',
        [task_id, handoff_from])
    }
    await client.query(
      `UPDATE tech_work_assignment
          SET accept_state = 'accepted', responded_at = now(), is_lead = $2, updated_at = now()
        WHERE id = $1`,
      [assignmentId, inheritLead])
    await client.query('COMMIT')
    res.json({ success: true })

    const actor = await userName(req.user.id)
    notifyInfo([handoff_from, assigned_by], `${actor} đã CHẤP NHẬN việc được chuyển:\n${await taskTitle(task_id)}`, { link: techTaskLink(task_id) })
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {})
    console.error('techWork acceptHandoff:', err)
    res.status(500).json({ error: 'Không thể chấp nhận việc.' })
  } finally {
    client.release()
  }
}

// POST /tech-work/assignments/:id/reject — người nhận từ chối; người giữ cũ giữ nguyên.
export async function rejectHandoff(req, res) {
  const assignmentId = parseInt(req.params.id)
  try {
    const { rows } = await pool.query(
      `UPDATE tech_work_assignment
          SET accept_state = 'rejected', is_active = false, responded_at = now(), updated_at = now()
        WHERE id = $1 RETURNING task_id, handoff_from, assigned_by`,
      [assignmentId])
    res.json({ success: true })

    if (rows.length) {
      const { task_id, handoff_from, assigned_by } = rows[0]
      const actor = await userName(req.user.id)
      notifyInfo([handoff_from, assigned_by], `${actor} đã TỪ CHỐI việc được chuyển:\n${await taskTitle(task_id)}`, { link: techTaskLink(task_id) })
    }
  } catch (err) {
    console.error('techWork rejectHandoff:', err)
    res.status(500).json({ error: 'Không thể từ chối việc.' })
  }
}

// POST /tech-work/tasks/:id/escalate  { note } — người nhận đẩy việc lên trưởng/phó phòng.
export async function escalate(req, res) {
  const taskId = parseInt(req.params.id)
  const note = req.body?.note?.trim() || null
  try {
    const { rowCount } = await pool.query(
      `UPDATE tech_work_task
          SET escalated = true, escalated_by = $2, escalated_at = now(), escalation_note = $3, updated_at = now()
        WHERE id = $1`,
      [taskId, req.user.id, note])
    if (!rowCount) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    res.json({ success: true })

    const actor = await userName(req.user.id)
    notifyHeads(actionText(`${actor} ĐẨY CẤP TRÊN công việc:\n${await taskTitle(taskId)}${note ? `\nLý do: ${note}` : ''}`), { link: techTaskLink(taskId) })
  } catch (err) {
    console.error('techWork escalate:', err)
    res.status(500).json({ error: 'Không thể đẩy việc lên cấp trên.' })
  }
}

// POST /tech-work/tasks/:id/escalate-resolve — trưởng/phó phòng gỡ cờ sau khi đã xử lý.
export async function escalateResolve(req, res) {
  const taskId = parseInt(req.params.id)
  try {
    const { rows } = await pool.query(
      'UPDATE tech_work_task SET escalated = false, updated_at = now() WHERE id = $1 RETURNING escalated_by, title',
      [taskId])
    if (!rows.length) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
    res.json({ success: true })

    // Báo người đã đẩy việc lên rằng cấp trên đã xử lý (trừ chính họ).
    const { escalated_by, title } = rows[0]
    if (escalated_by && escalated_by !== req.user.id) {
      const actor = await userName(req.user.id)
      notifyInfo([escalated_by], `${actor} đã xử lý việc bạn đẩy lên cấp trên:\n${title}`, { link: techTaskLink(taskId) })
    }
  } catch (err) {
    console.error('techWork escalateResolve:', err)
    res.status(500).json({ error: 'Không thể gỡ cờ.' })
  }
}
