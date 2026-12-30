import { pool } from '../db.js'

// ─────────────────────────────────────────────────────────────────────────────
// CÂY VIỆC PHÒNG (dept_work_task.parent_id): cha → con → cháu, tối đa 3 cấp.
// Quy tắc:
//   • Còn việc con/cháu chưa xong thì việc cha KHÔNG được hoàn thành. "Chưa xong" gồm cả việc
//     đã báo xong nhưng đang chờ xác nhận; việc Hủy không tính. Con xong hết thì cha vẫn phải
//     tự báo hoàn thành (khác công việc hợp đồng: cha tự hoàn thành theo con).
//   • Việc con mở lại → các việc cha đang "Hoàn thành" về "Đang thực hiện".
//   • Không thêm việc chưa xong vào dưới việc cha đã Hoàn thành/Hủy.
// Mọi thao tác đổi cây hoặc trạng thái phải gọi lockTree() đầu transaction, nếu không hai
// người thao tác cùng lúc có thể tạo ra cha đã xong mà con chưa xong.
// ─────────────────────────────────────────────────────────────────────────────

export const MAX_LEVEL = 3
const TREE_LOCK = 1130001
export const lockTree = (client) => client.query('SELECT pg_advisory_xact_lock($1)', [TREE_LOCK])

// Lỗi nghiệp vụ: nơi gọi trả về cho client nguyên văn message với mã `status`.
export class TreeError extends Error {
  constructor(message, status = 400) { super(message); this.status = status }
}

// Chạy fn trong transaction đã khóa cây; lỗi thì rollback rồi ném tiếp.
export async function withTree(fn) {
  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    await lockTree(client)
    const out = await fn(client)
    await client.query('COMMIT')
    return out
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {})
    throw err
  } finally {
    client.release()
  }
}

// parent_id client gửi: undefined = không gửi (giữ nguyên), null = việc gốc.
export function parseParentId(raw) {
  if (raw === undefined) return undefined
  if (raw === null || raw === '') return null
  if (!/^\d+$/.test(String(raw))) throw new TreeError('Việc cha không hợp lệ.')
  return Number(raw)
}

const DOWN = `WITH RECURSIVE d AS (
  SELECT id, 1 AS lv FROM dept_work_task WHERE id = $1
  UNION ALL SELECT c.id, d.lv + 1 FROM dept_work_task c JOIN d ON c.parent_id = d.id)`
const UP = `WITH RECURSIVE u AS (
  SELECT id, parent_id, 1 AS lv FROM dept_work_task WHERE id = $1
  UNION ALL SELECT p.id, p.parent_id, u.lv + 1 FROM dept_work_task p JOIN u ON p.id = u.parent_id)`

const isClosed = (t) => (t.status === 'Hoàn thành' && !t.completion_pending) || t.status === 'Hủy'

// Kiểm việc cha cho việc mới (taskId null) hoặc việc đang được chuyển sang cha khác.
// `task` = trạng thái của việc đó. Trả bản ghi việc cha.
export async function checkParent(client, { parentId, departmentId, taskId = null, task }) {
  const { rows } = await client.query(
    `SELECT id, title, status, completion_pending, created_by, origin, customer_name, customer_contact, team_id
       FROM dept_work_task WHERE id = $1 AND department_id = $2`, [parentId, departmentId])
  const parent = rows[0]
  if (!parent) throw new TreeError('Không tìm thấy việc cha.', 404)

  let height = 1, closed = isClosed(task)
  if (taskId) {
    const { rows: down } = await client.query(
      `${DOWN} SELECT d.id, d.lv, t.status, t.completion_pending FROM d JOIN dept_work_task t ON t.id = d.id`, [taskId])
    if (down.some(r => Number(r.id) === Number(parentId))) {
      throw new TreeError('Không thể chọn chính việc này hoặc việc con của nó làm việc cha.')
    }
    height = Math.max(...down.map(r => r.lv))
    closed &&= down.every(r => Number(r.id) === Number(taskId) || isClosed(r))
  }
  const { rows: up } = await client.query(`${UP} SELECT max(lv)::int AS lv FROM u`, [parentId])
  if (up[0].lv + height > MAX_LEVEL) {
    throw new TreeError(`Chỉ chia được tối đa ${MAX_LEVEL} cấp: việc cha → việc con → việc cháu.`)
  }
  if ((parent.status === 'Hoàn thành' || parent.status === 'Hủy') && !closed) {
    throw new TreeError(`Việc cha "${parent.title}" đang ở trạng thái "${parent.status}". `
      + 'Hãy đổi việc cha về "Đang thực hiện" rồi thêm việc con.')
  }
  return parent
}

// Chặn hoàn thành khi còn việc con/cháu chưa xong.
export async function assertChildrenDone(client, taskId) {
  const { rows } = await client.query(
    `${DOWN} SELECT t.title, t.completion_pending FROM d JOIN dept_work_task t ON t.id = d.id
      WHERE t.id <> $1 AND (t.status NOT IN ('Hoàn thành', 'Hủy') OR t.completion_pending)
      ORDER BY t.id`, [taskId])
  if (!rows.length) return
  const names = rows.slice(0, 5).map(r => `• ${r.title}${r.completion_pending ? ' (chờ xác nhận)' : ''}`)
  if (rows.length > 5) names.push(`… và ${rows.length - 5} việc khác`)
  throw new TreeError(`Chưa thể hoàn thành: còn ${rows.length} việc con chưa xong.\n${names.join('\n')}`)
}

// Việc con vừa mở lại → mở lại mọi việc cha đang "Hoàn thành". Trả [{id, title}] đã mở lại.
export async function reopenAncestors(client, taskId) {
  const { rows } = await client.query(
    `${UP} UPDATE dept_work_task t SET
        status = 'Đang thực hiện', completed_at = NULL, completion_pending = false,
        completion_requested_by = NULL, completion_requested_at = NULL,
        completion_approved_by = NULL, completion_approved_at = NULL, updated_at = now()
       FROM u WHERE t.id = u.id AND t.id <> $1 AND t.status = 'Hoàn thành'
      RETURNING t.id, t.title`, [taskId])
  return rows
}

// Người có vai trò ở việc CHA/ÔNG của từng việc (không tính chính việc đó).
//   is_upper_lead   = nhóm trưởng (đã nhận việc) của một việc cấp trên → duyệt/chỉ đạo việc con
//   is_upper_member = người nhận hoặc người tạo một việc cấp trên      → xem + trao đổi
export async function upperRoles(taskIds, userId) {
  const { rows } = await pool.query(
    `WITH RECURSIVE u AS (
       SELECT id AS task_id, parent_id FROM dept_work_task WHERE id = ANY($1::bigint[])
       UNION ALL SELECT u.task_id, p.parent_id FROM u JOIN dept_work_task p ON p.id = u.parent_id)
     SELECT u.task_id,
            bool_or(COALESCE(a.is_lead AND a.accept_state = 'accepted', false)) AS lead,
            bool_or(a.id IS NOT NULL OR p.created_by = $2) AS member
       FROM u JOIN dept_work_task p ON p.id = u.parent_id
       LEFT JOIN dept_work_assignment a ON a.task_id = p.id AND a.assignee_id = $2 AND a.is_active
      GROUP BY u.task_id`, [taskIds, userId])
  return new Map(rows.map(r => [String(r.task_id), { lead: r.lead, member: r.member }]))
}

export async function upperRole(taskId, userId) {
  return (await upperRoles([taskId], userId)).get(String(taskId)) || { lead: false, member: false }
}

// Gắn cờ vai trò cấp trên cho danh sách trả về client.
export async function attachUpper(rows, userId) {
  const map = rows.length ? await upperRoles(rows.map(r => r.id), userId) : new Map()
  for (const r of rows) {
    const u = map.get(String(r.id))
    r.is_upper_lead = !!u?.lead
    r.is_upper_member = !!u?.member
  }
  return rows
}

// Nhóm trưởng các việc cấp trên — người cần biết khi việc con báo hoàn thành.
export async function upperLeadIds(taskId) {
  const { rows } = await pool.query(
    `${UP} SELECT DISTINCT a.assignee_id FROM u JOIN dept_work_assignment a ON a.task_id = u.id
      WHERE u.id <> $1 AND a.is_active AND a.is_lead AND a.accept_state = 'accepted'`, [taskId])
  return rows.map(r => r.assignee_id)
}
