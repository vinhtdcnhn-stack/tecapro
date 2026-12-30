// Báo cáo công việc theo kỳ [from, to]: chia nhóm, tình trạng, xuất Excel.
// Nhóm đã xong / đang làm dùng chung periodGroup với Bảng công việc để hai nơi ra cùng con số.
import { daysBetween, todayISO } from '../../lib/dateOnly'
import { periodGroup, completedDay } from './deptWorkFilters'
import { treeRows, countWork, parentPath } from './deptWorkTree'
import { assigneesSummary } from './deptWorkUtils'

const GROUPS = [
  { key: 'done', title: 'Đã hoàn thành' },
  { key: 'doing', title: 'Chưa hoàn thành — đang thực hiện' },
  { key: 'waiting', title: 'Chưa hoàn thành — chờ xử lý' },
]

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

// [{ key, title, count, rows: [{ task, depth, no, state, reports }] }]. Việc cha có việc con hiện
// bên dưới chỉ là tiêu đề: không đánh số, không đếm (giống Bảng công việc).
export function buildReport(tasks, entries, range, personId) {
  const byTask = new Map()
  for (const e of entries) byTask.set(String(e.task_id), [...(byTask.get(String(e.task_id)) || []), e])
  const ofPerson = (t) => !personId || !!t.assignees?.some(a => String(a.assignee_id) === String(personId))
  return GROUPS.map(g => {
    const tree = treeRows(tasks, () => true, t => ofPerson(t) && reportGroup(t, range) === g.key)
    let no = 0
    return {
      ...g,
      count: countWork(tree),
      rows: tree.map(r => ({
        ...r,
        no: r.hasKids ? null : ++no,
        // Việc cha chỉ đứng làm tiêu đề (không thuộc nhóm này) thì không ghi tình trạng/báo cáo.
        state: r.context ? null : reportState(r.task, g.key, range),
        completedOn: g.key === 'done' && !r.context ? completedDay(r.task) : null,
        reports: r.context ? [] : byTask.get(String(r.task.id)) || [],
      })),
    }
  })
}

const vnFmt = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })
export const reportLine = (e) => `${dmy(vnFmt.format(new Date(e.created_at)))} — ${e.author_name || '?'}: ${e.content}`

// ── Excel ────────────────────────────────────────────────────────────────────
const HEAD = ['STT', 'Mã đầu việc', 'Công việc', 'Người nhận', 'Bắt đầu', 'Hạn', 'Hoàn thành', 'Tình trạng', 'Báo cáo trong kỳ']
const WIDTHS = [6, 16, 44, 28, 12, 12, 12, 22, 60]
const HEAD_ROW = 3

export function reportSheetRows(groups, range, who) {
  const aoa = [
    ['BÁO CÁO CÔNG VIỆC'],
    [`Từ ngày ${dmy(range.from)} đến ngày ${dmy(range.to)}${who ? ` — ${who}` : ''}`],
    [],
    HEAD,
  ]
  const groupRows = [], titleRows = []
  for (const g of groups) {
    groupRows.push(aoa.length)
    aoa.push([`${g.title} (${g.count})`])
    if (!g.rows.length) aoa.push(['', '', 'Không có việc nào.'])
    for (const r of g.rows) {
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
  }
  return { aoa, groupRows, titleRows }
}

export async function exportReport(groups, range, who) {
  const mod = await import('xlsx-js-style')
  const XLSX = mod.default || mod
  const { aoa, groupRows, titleRows } = reportSheetRows(groups, range, who)
  const ws = XLSX.utils.aoa_to_sheet(aoa)
  const last = HEAD.length - 1
  ws['!cols'] = WIDTHS.map(wch => ({ wch }))
  ws['!merges'] = [0, 1, ...groupRows].map(r => ({ s: { r, c: 0 }, e: { r, c: last } }))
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
      const strong = r === HEAD_ROW || groupRows.includes(r)
      ws[ref].s = {
        border,
        font: { bold: strong || titleRows.includes(r) },
        alignment: { vertical: 'top', wrapText: true, horizontal: r === HEAD_ROW || c === 0 && !strong ? 'center' : 'left' },
        ...(strong && { fill: { fgColor: { rgb: r === HEAD_ROW ? 'D9EAD3' : 'F1F5F9' } } }),
      }
    }
  }
  const wb = XLSX.utils.book_new()
  XLSX.utils.book_append_sheet(wb, ws, 'Báo cáo công việc')
  XLSX.writeFile(wb, `Bao_cao_cong_viec_${range.from}_${range.to}.xlsx`)
}
