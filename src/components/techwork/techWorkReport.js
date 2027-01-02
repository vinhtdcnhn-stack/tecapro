// Báo cáo công việc theo kỳ [from, to]: một danh sách chung, tình trạng, xuất Excel.
// Việc nào thuộc kỳ, đã xong hay đang làm: dùng chung periodGroup với Bảng công việc để hai nơi ra cùng con số.
import { daysBetween, todayISO } from '../../lib/dateOnly'
import { periodGroup, completedDay } from './techWorkFilters'
import { treeRows, parentPath } from './techWorkTree'
import { assigneesSummary } from './techWorkUtils'

// 'yyyy-mm-dd' → 'dd/mm/yyyy' không qua Date nên không lệch múi giờ.
export const dmy = (iso) => (iso ? String(iso).slice(0, 10).split('-').reverse().join('/') : '')

export function reportGroup(t, range) {
  if (t.status === 'Chờ xử lý') return t.start_date && t.start_date <= range.to ? 'waiting' : null
  return periodGroup(t, range)
}

// Tình trạng TẠI CUỐI KỲ (kỳ chưa hết: tính đến hôm nay) → { text, late }.
export function reportState(t, group, { to }, today = todayISO()) {
  const due = t.due_date ? String(t.due_date).slice(0, 10) : null
  if (group === 'done') {
    const late = due ? daysBetween(due, completedDay(t)) : 0
    const parts = [late > 0 ? `Xong trễ ${late} ngày` : 'Đã xong']
    if (t.completion_pending) parts.push('chờ xác nhận')
    return { text: parts.join(', '), late: late > 0 }
  }
  const over = due ? daysBetween(due, today <= to ? today : to) : 0
  // Kỳ đã qua: hạn đúng ngày cuối kỳ mà hết ngày chưa xong cũng là quá hạn.
  if (over > 0 || (due && due === to && today > to)) {
    return { text: over > 0 ? `Quá hạn ${over} ngày` : 'Quá hạn', late: true }
  }
  return { text: group === 'waiting' ? 'Chờ xử lý' : 'Đang làm', late: false }
}

// [{ task, depth, no, state, completedOn, reports }]. Việc cha có việc con hiện bên dưới chỉ là
// tiêu đề: không đánh số (giống Bảng công việc).
export function buildReport(tasks, entries, range, personId) {
  const byTask = new Map()
  for (const e of entries) byTask.set(String(e.task_id), [...(byTask.get(String(e.task_id)) || []), e])
  const ofPerson = (t) => !personId || !!t.assignees?.some(a => String(a.assignee_id) === String(personId))
  let no = 0
  return treeRows(tasks, () => true, t => ofPerson(t) && !!reportGroup(t, range)).map(r => {
    const group = r.context ? null : reportGroup(r.task, range)
    return {
      ...r,
      no: r.hasKids ? null : ++no,
      // Việc cha chỉ đứng làm tiêu đề (không thuộc kỳ) thì không ghi tình trạng/báo cáo.
      state: group && reportState(r.task, group, range),
      completedOn: group === 'done' ? completedDay(r.task) : null,
      reports: group ? byTask.get(String(r.task.id)) || [] : [],
    }
  })
}

const vnFmt = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })
export const reportLine = (e) => `${dmy(vnFmt.format(new Date(e.created_at)))} — ${e.author_name || '?'}: ${e.content}`

// ── Excel ────────────────────────────────────────────────────────────────────
const HEAD = ['STT', 'Mã đầu việc', 'Công việc', 'Người nhận', 'Bắt đầu', 'Hạn', 'Hoàn thành', 'Tình trạng', 'Báo cáo trong kỳ']
const WIDTHS = [6, 16, 44, 28, 12, 12, 12, 22, 60]
const HEAD_ROW = 3

export function reportSheetRows(rows, range, who) {
  const aoa = [
    ['BÁO CÁO CÔNG VIỆC'],
    [`Từ ngày ${dmy(range.from)} đến ngày ${dmy(range.to)}${who ? ` — ${who}` : ''}`],
    [],
    HEAD,
  ]
  const titleRows = []
  if (!rows.length) aoa.push(['', '', 'Không có việc nào.'])
  for (const r of rows) {
    const t = r.task
    if (r.hasKids) titleRows.push(aoa.length)
    const parent = r.depth === 0 && t.parent_id ? `\n(Thuộc việc: ${parentPath(t)})` : ''
    aoa.push([
      r.no ?? '', t.task_code || '', `${'     '.repeat(r.depth)}${t.title}${parent}`, assigneesSummary(t.assignees),
      dmy(t.start_date), dmy(t.due_date), dmy(r.completedOn), r.state?.text || '',
      // Ô Excel chứa tối đa 32.767 ký tự.
      r.reports.map(reportLine).join('\n').slice(0, 32000),
    ])
  }
  return { aoa, titleRows }
}

export async function exportReport(rows, range, who) {
  const mod = await import('xlsx-js-style')
  const XLSX = mod.default || mod
  const { aoa, titleRows } = reportSheetRows(rows, range, who)
  const ws = XLSX.utils.aoa_to_sheet(aoa)
  const last = HEAD.length - 1
  ws['!cols'] = WIDTHS.map(wch => ({ wch }))
  ws['!merges'] = [0, 1].map(r => ({ s: { r, c: 0 }, e: { r, c: last } }))
  const line = { style: 'thin', color: { rgb: 'BFBFBF' } }
  const border = { top: line, bottom: line, left: line, right: line }
  for (let r = 0; r < aoa.length; r++) {
    for (let c = 0; c <= last; c++) {
      const ref = XLSX.utils.encode_cell({ r, c })
      if (r < HEAD_ROW) {
        if (ws[ref]) ws[ref].s = { font: { bold: r === 0, sz: r === 0 ? 14 : 11 }, alignment: { horizontal: 'center' } }
        continue
      }
      ws[ref] ??= { t: 's', v: '' }
      const head = r === HEAD_ROW
      ws[ref].s = {
        border,
        font: { bold: head || titleRows.includes(r) },
        alignment: { vertical: 'top', wrapText: true, horizontal: head || c === 0 ? 'center' : 'left' },
        ...(head && { fill: { fgColor: { rgb: 'D9EAD3' } } }),
      }
    }
  }
  const wb = XLSX.utils.book_new()
  XLSX.utils.book_append_sheet(wb, ws, 'Báo cáo công việc')
  XLSX.writeFile(wb, `Bao_cao_cong_viec_${range.from}_${range.to}.xlsx`)
}
