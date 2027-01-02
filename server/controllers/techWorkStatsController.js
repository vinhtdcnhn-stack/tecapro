import { pool } from '../db.js'
import { TECH_WORK_DEPT_ID } from '../middleware/techWorkAccess.js'
import { vnDay, vnToday } from '../utils/techWorkFields.js'

// ──────────────────────────────────────────────────────────────────────────────
// Thống kê số việc của ban theo NĂM (chỉ trưởng/phó ban + admin — gác ở route).
//   • Việc thuộc năm Y nếu thời gian làm [ngày bắt đầu → ngày hoàn thành | nay] giao với Y;
//     không tính việc Hủy.
//   • Tình trạng tính TẠI CUỐI NĂM Y (năm nay: hôm nay), vì DB không lưu lịch sử trạng thái:
//     hoàn thành sau 31/12/Y thì trong năm Y vẫn là "đang làm" — khớp quy tắc lọc kỳ ở bảng việc.
//   • Quá hạn là số việc CHƯA xong đã qua hạn, nằm sẵn trong đang làm / chờ xử lý.
//   • Việc cha và từng việc con đều là một việc (đếm riêng, theo người nhận của chính nó).
//   • Việc giao nhiều người: tính cho từng người (lượt đã nhận), tổng của ban đếm một lần.
// Trả kèm `tasks` để client bấm vào số là mở đúng danh sách, không cần gọi thêm.
// ──────────────────────────────────────────────────────────────────────────────

const emptyCount = () => ({ total: 0, done: 0, doing: 0, waiting: 0, overdue: 0 })
function count(acc, t) {
  acc.total++
  acc[t.bucket]++
  if (t.overdue) acc.overdue++
}

// GET /tech-work/stats?year=YYYY
export async function getStats(req, res) {
  const today = vnToday()
  const thisYear = Number(today.slice(0, 4))
  const year = req.query.year === undefined ? thisYear : Number(req.query.year)
  if (!Number.isInteger(year) || year < 2000 || year > thisYear) {
    return res.status(400).json({ error: 'Năm không hợp lệ.' })
  }
  const from = `${year}-01-01`, to = `${year}-12-31`
  // Hạn trước mốc này mà chưa xong = quá hạn (hạn đúng hôm nay chưa tính quá hạn).
  const overdueBefore = today <= to ? today : `${year + 1}-01-01`
  try {
    const [{ rows: raw }, { rows: members }, { rows: first }] = await Promise.all([
      pool.query(
        `SELECT t.id, t.title, t.task_code, t.status, t.start_date, t.due_date, t.completed_at, t.parent_id,
                COALESCE((
                  SELECT json_agg(json_build_object('user_id', u.id, 'full_name', u.full_name)
                                  ORDER BY a.is_lead DESC, u.full_name)
                    FROM tech_work_assignment a JOIN app_user u ON u.id = a.assignee_id
                   WHERE a.task_id = t.id AND a.is_active AND a.accept_state = 'accepted'
                ), '[]') AS assignees
           FROM tech_work_task t
          WHERE t.department_id = $1 AND t.status <> 'Hủy' AND t.start_date <= $3::date
            AND (t.status <> 'Hoàn thành'
                 OR (t.completed_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::date >= $2::date)
          ORDER BY t.start_date DESC, t.id DESC`,
        [TECH_WORK_DEPT_ID, from, to]),
      pool.query(
        `SELECT id AS user_id, full_name FROM app_user
          WHERE department_id = $1 AND is_active IS NOT FALSE ORDER BY full_name`,
        [TECH_WORK_DEPT_ID]),
      pool.query(
        `SELECT min(extract(year FROM start_date))::int AS y FROM tech_work_task WHERE department_id = $1`,
        [TECH_WORK_DEPT_ID]),
    ])

    const total = { ...emptyCount(), subtasks: 0 }   // subtasks: số việc con nằm trong tổng
    // Người trong ban luôn có dòng (kể cả 0 việc); người đã nghỉ/chuyển ban có việc thì thêm vào.
    const people = new Map(members.map(m => [m.user_id, { ...m, ...emptyCount() }]))
    const unassigned = emptyCount()

    const tasks = raw.map(({ completed_at, ...t }) => {
      const completedOn = t.status === 'Hoàn thành' && completed_at ? vnDay(completed_at) : null
      const bucket = completedOn && completedOn <= to ? 'done'
        : t.status === 'Chờ xử lý' ? 'waiting' : 'doing'
      return {
        ...t, completed_on: completedOn, bucket,
        overdue: bucket !== 'done' && !!t.due_date && t.due_date < overdueBefore,
      }
    })
    for (const t of tasks) {
      count(total, t)
      if (t.parent_id) total.subtasks++
      if (!t.assignees.length) count(unassigned, t)
      for (const a of t.assignees) {
        if (!people.has(a.user_id)) people.set(a.user_id, { ...a, ...emptyCount() })
        count(people.get(a.user_id), t)
      }
    }
    res.json({
      year, first_year: Math.min(first[0]?.y ?? thisYear, thisYear), this_year: thisYear,
      total, unassigned, rows: [...people.values()], tasks,
    })
  } catch (err) {
    console.error('techWork getStats:', err)
    res.status(500).json({ error: 'Không thể tải thống kê công việc.' })
  }
}
