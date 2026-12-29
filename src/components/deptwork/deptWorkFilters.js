// Lọc bảng việc phòng: tìm kiếm không dấu + lọc theo kỳ (tuần/tháng/khoảng ngày).
// Quy tắc kỳ phải khớp server/controllers/deptWorkStatsController.js và app
// (mobile/lib/features/deptwork/dw_filters.dart).
import { daysBetween, todayISO } from '../../lib/dateOnly'

// ── Tìm kiếm ─────────────────────────────────────────────────────────────────
// Không phân biệt hoa thường và dấu tiếng Việt ("Điều hòa" ~ "dieu hoa").
export const foldVi = (s) => String(s ?? '').toLowerCase()
  .normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/đ/g, 'd')

export function matchesSearch(t, query) {
  const q = foldVi(query).trim()
  if (!q) return true
  return [t.title, t.task_code, t.customer_name, t.description, ...(t.assignees || []).map(a => a.assignee_name)]
    .some(v => foldVi(v).includes(q))
}

// ── Kỳ ───────────────────────────────────────────────────────────────────────
export const PERIODS = [
  { key: '', label: 'Mọi thời gian' },
  { key: 'week', label: 'Tuần này' },
  { key: 'lastWeek', label: 'Tuần trước' },
  { key: 'month', label: 'Tháng này' },
  { key: 'custom', label: 'Khoảng ngày…' },
]

const isoUTC = (ms) => new Date(ms).toISOString().slice(0, 10)

// Khoảng [from, to] của kỳ chứa ngày `today`; tuần từ thứ Hai đến Chủ nhật.
export function periodRange(key, today = todayISO()) {
  const [y, m, d] = today.split('-').map(Number)
  if (key === 'month') return { from: isoUTC(Date.UTC(y, m - 1, 1)), to: isoUTC(Date.UTC(y, m, 0)) }
  const sinceMonday = (new Date(Date.UTC(y, m - 1, d)).getUTCDay() + 6) % 7
  const monday = Date.UTC(y, m - 1, d - sinceMonday - (key === 'lastWeek' ? 7 : 0))
  return { from: isoUTC(monday), to: isoUTC(monday + 6 * 86400000) }
}

const vnFmt = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })
// Ngày hoàn thành theo giờ VN, null nếu việc chưa xong.
export const completedDay = (t) =>
  t.status === 'Hoàn thành' && t.completed_at ? vnFmt.format(new Date(t.completed_at)) : null

// Việc thuộc nhóm nào trong kỳ: 'done' | 'doing' | null (không thuộc kỳ).
// DB không lưu lịch sử trạng thái → kỳ đã qua suy từ ngày bắt đầu và ngày hoàn thành.
export function periodGroup(t, { from, to }) {
  if (t.status === 'Hủy' || t.status === 'Chờ xử lý') return null
  const done = completedDay(t)
  if (done && done >= from && done <= to) return 'done'
  if (t.start_date && t.start_date <= to && (!done || done > to)) return 'doing'
  return null
}

// ── Thời gian làm ────────────────────────────────────────────────────────────
// Tính cả ngày đầu lẫn ngày cuối: bắt đầu hôm nay = "đã 1 ngày".
export function durationText(t) {
  if (!t.start_date || t.status === 'Hủy') return ''
  const done = completedDay(t)
  const n = daysBetween(t.start_date, done || todayISO()) + 1
  if (done) return `làm trong ${Math.max(n, 1)} ngày`
  return n < 1 ? 'chưa tới ngày bắt đầu' : `đã ${n} ngày`
}
