// Chuẩn hóa danh sách người nhận → [{user_id, is_lead, instructions}], đúng MỘT nhóm trưởng.
export function normalizeAssignees(raw, fallbackLeadUserId) {
  const seen = new Set()
  const out = []
  for (const a of Array.isArray(raw) ? raw : []) {
    const uid = parseInt(a?.user_id ?? a)
    if (!uid || seen.has(uid)) continue
    seen.add(uid)
    out.push({ user_id: uid, is_lead: !!a?.is_lead, instructions: a?.instructions?.trim() || null })
  }
  if (!out.length && fallbackLeadUserId) {
    out.push({ user_id: fallbackLeadUserId, is_lead: true, instructions: null })
  }
  let leadIdx = out.findIndex(a => a.is_lead)
  if (leadIdx === -1) leadIdx = 0
  out.forEach((a, i) => { a.is_lead = i === leadIdx })
  return out
}

// Đưa người nhận của việc về đúng danh sách `wanted` (đã normalize) khi quản lý sửa việc.
// Chạy trong transaction của nơi gọi. Trả { added, removed } (user id) để báo người liên quan.
//   • Bỏ khỏi danh sách: lượt giao ngừng hiệu lực; lượt đang chờ nhận thì hủy luôn để người đó
//     không bấm "Chấp nhận" được nữa.
//   • Giữ lại: giữ nguyên lượt giao, chỉ cập nhật cờ nhóm trưởng.
//   • Lượt chuyển việc đang chờ nhận: coi như đã nhận nếu quản lý chọn người đó làm nhóm trưởng
//     hoặc đã bỏ người chuyển ra — nếu không việc sẽ không còn ai giữ.
export async function syncAssignees(client, taskId, wanted, actorId) {
  const { rows: current } = await client.query(
    `SELECT id, assignee_id, is_lead, accept_state, handoff_from
       FROM tech_work_assignment WHERE task_id = $1 AND is_active FOR UPDATE`, [taskId])
  const want = new Map(wanted.map(a => [a.user_id, a]))
  const removed = current.filter(c => !want.has(c.assignee_id))
  if (removed.length) {
    await client.query(
      `UPDATE tech_work_assignment SET
         is_active = false,
         accept_state = CASE WHEN accept_state = 'pending' THEN 'rejected' ELSE accept_state END,
         updated_at = now()
       WHERE id = ANY($1::bigint[])`, [removed.map(c => c.id)])
  }
  for (const c of current) {
    const a = want.get(c.assignee_id)
    if (!a) continue
    const accept = c.accept_state === 'pending' && (a.is_lead || !want.has(c.handoff_from))
    if (!!c.is_lead === a.is_lead && !accept) continue
    await client.query(
      `UPDATE tech_work_assignment SET
         is_lead = $2,
         accept_state = CASE WHEN $3 THEN 'accepted' ELSE accept_state END,
         responded_at = CASE WHEN $3 THEN now() ELSE responded_at END,
         updated_at = now()
       WHERE id = $1`, [c.id, a.is_lead, accept])
  }
  const have = new Set(current.map(c => c.assignee_id))
  const added = wanted.filter(a => !have.has(a.user_id))
  for (const a of added) {
    await client.query(
      `INSERT INTO tech_work_assignment (task_id, assignee_id, assigned_by, is_lead, instructions, accept_state)
       VALUES ($1,$2,$3,$4,$5,'accepted')`,
      [taskId, a.user_id, actorId, a.is_lead, a.instructions])
  }
  return { added: added.map(a => a.user_id), removed: removed.map(c => c.assignee_id) }
}
