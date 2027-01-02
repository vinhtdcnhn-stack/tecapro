// Cây việc phòng trên client (cha → con → cháu). Quy tắc phải khớp server
// (server/services/techWorkTree.js) và app (mobile/lib/features/techwork/tw_tree.dart).
export const MAX_LEVEL = 3
const key = (v) => (v == null ? '' : String(v))
const same = (a, b) => a != null && b != null && String(a) === String(b)

export const childrenOf = (tasks, id) => tasks.filter(t => same(t.parent_id, id))

// "Việc ông › Việc cha" — rỗng nếu là việc gốc.
export const parentPath = (t) => [t.grandparent_title, t.parent_title].filter(Boolean).join(' › ')

// Đã đóng hẳn: xong (không còn chờ xác nhận) hoặc hủy.
const isClosed = (t) => (t.status === 'Hoàn thành' && !t.completion_pending) || t.status === 'Hủy'

// Việc cấp trên CÓ TRONG danh sách người dùng xem được, gần nhất trước.
function ancestors(t, byId) {
  const out = []
  for (let p = byId.get(key(t.parent_id)); p && out.length < MAX_LEVEL; p = byId.get(key(p.parent_id))) out.push(p)
  return out
}

// Xếp việc thành cây để hiển thị: [{ task, depth, context }].
//   • matchSearch: việc khớp thì hiện cả các việc con của nó (gõ tên dự án ra cả cây).
//   • matchFilter: lọc trạng thái, áp cho từng việc.
//   • Việc cha không khớp nhưng có việc con khớp vẫn hiện, đánh dấu context (hiện mờ).
//   • Cây nằm ở vị trí của việc đứng đầu trong thứ tự gốc (việc con gấp kéo cả cây lên).
export function treeRows(tasks, matchSearch, matchFilter) {
  const byId = new Map(tasks.map(t => [key(t.id), t]))
  const hit = new Set(), shown = new Set(), roots = []
  for (const t of tasks) {
    const up = ancestors(t, byId)
    if (!matchFilter(t) || ![t, ...up].some(matchSearch)) continue
    hit.add(key(t.id))
    for (const x of [t, ...up]) shown.add(key(x.id))
    const root = up.at(-1) || t
    if (!roots.includes(root)) roots.push(root)
  }
  const kids = new Map()
  for (const t of tasks) {
    if (!shown.has(key(t.id)) || !byId.has(key(t.parent_id))) continue
    kids.set(key(t.parent_id), [...(kids.get(key(t.parent_id)) || []), t])
  }
  const out = []
  const walk = (t, depth) => {
    const sub = kids.get(key(t.id)) || []
    out.push({ task: t, depth, context: !hit.has(key(t.id)), hasKids: sub.length > 0 })
    sub.forEach(c => walk(c, depth + 1))
  }
  roots.forEach(r => walk(r, 0))
  return out
}

// Số đầu việc của một danh sách cây: việc cha có việc con hiện bên dưới chỉ là tiêu đề, không đếm.
export const countWork = (rows) => rows.filter(r => !r.hasKids).length

// Còn việc con chưa xong thì chưa chốt được việc cha → ẩn ô trạng thái của việc cha; việc con
// xong hết ô hiện lại. Việc cha đã Hủy vẫn hiện để biết là đã hủy.
export const statusHidden = (t) => t.child_count > t.child_done_count && t.status !== 'Hủy'

// Bỏ các dòng nằm dưới việc đang thu gọn.
export function hideCollapsed(rows, collapsed) {
  let limit = Infinity
  return rows.filter(r => {
    if (r.depth > limit) return false
    limit = collapsed.has(key(r.task.id)) ? r.depth : Infinity
    return true
  })
}

// Thêm việc con: quản lý, người tạo, mọi người đã nhận việc, nhóm trưởng việc cấp trên.
export function canAddChild(t, uid, canManage) {
  if (!t || t.level >= MAX_LEVEL || t.status === 'Hoàn thành' || t.status === 'Hủy') return false
  return canManage || t.is_upper_lead || same(t.created_by, uid)
    || !!t.assignees?.some(a => same(a.assignee_id, uid) && a.accept_state === 'accepted')
}

// Các việc chọn được làm việc cha cho `task` (null = việc đang tạo mới).
export function parentOptions(tasks, task) {
  const banned = new Set(), heightFrom = (t) => {
    banned.add(key(t.id))
    return 1 + Math.max(0, ...childrenOf(tasks, t.id).map(heightFrom))
  }
  const height = task ? heightFrom(task) : 1
  return tasks.filter(p => !banned.has(key(p.id)) && p.level + height <= MAX_LEVEL
    && (same(p.id, task?.parent_id) || !['Hoàn thành', 'Hủy'].includes(p.status) || (task && isClosed(task))))
}
