import { useState, useEffect, useMemo, Fragment } from 'react'
import { useNavigate } from 'react-router-dom'
import { API } from '../../config/api'
import { useCopyMenu } from '../common/useCopyMenu.jsx'
import DateInput from '../contracts/DateInput'
import useIsMobile from '../contracts/useIsMobile'
import { DEPTWORK_BASE } from './deptWorkNav'
import { PERIODS, periodRange } from './deptWorkFilters'
import { parentPath } from './deptWorkTree'
import { assigneesSummary } from './deptWorkUtils'
import { buildReport, exportReport, reportLine, dmy } from './deptWorkReport'

const REPORT_PERIODS = PERIODS.filter(p => p.key)

async function getJson(url) {
  const r = await fetch(url)
  const d = await r.json()
  if (!r.ok) throw new Error(d.error || 'Không tải được báo cáo.')
  return d
}

const Reports = ({ list }) => list.map(e => <div key={e.id} className="dw-rp-line">{reportLine(e)}</div>)

// Báo cáo việc đã / chưa hoàn thành từ ngày A đến ngày B, xem tại chỗ hoặc xuất Excel.
// Nhân viên thấy việc của mình; Trưởng/Phó ban thấy cả ban và lọc được theo người (server gác).
export default function ReportView({ members, canManage }) {
  const isMobile = useIsMobile()
  const navigate = useNavigate()
  const [period, setPeriod] = useState('week')
  const [range, setRange] = useState(() => periodRange('week'))
  const [person, setPerson] = useState('')
  const [loaded, setLoaded] = useState(null)   // { key, tasks, entries } | { key, error }
  const [exporting, setExporting] = useState(false)

  const badRange = range.from > range.to
  const key = `${range.from}|${range.to}`
  useEffect(() => {
    if (badRange) return undefined
    let alive = true
    Promise.all([
      getJson(`${API}/dept-work/tasks`),
      getJson(`${API}/dept-work/report-entries?from=${range.from}&to=${range.to}`),
    ])
      .then(([tasks, entries]) => { if (alive) setLoaded({ key, tasks, entries }) })
      .catch(e => { if (alive) setLoaded({ key, error: e.message || 'Không tải được báo cáo.' }) })
    return () => { alive = false }
  }, [key, badRange, range.from, range.to])

  const data = !badRange && loaded?.key === key ? loaded : null
  const groups = useMemo(
    () => (data?.tasks ? buildReport(data.tasks, data.entries, range, person) : null),
    [data, range, person])

  const link = (t) => `${DEPTWORK_BASE}/board?task=${t.id}`
  const { getRowProps, copyMenu } = useCopyMenu(
    (r) => [
      `📌 ${r.task.title}${r.state ? ` — ${r.state.text}` : ''}`,
      `Người nhận: ${assigneesSummary(r.task.assignees)}`,
      `Bắt đầu: ${dmy(r.task.start_date)} · Hạn: ${dmy(r.task.due_date) || '—'}`,
      ...r.reports.map(reportLine),
    ].join('\n'),
    (r) => r.task.title,
    (r) => link(r.task),
  )

  function changePeriod(k) {
    setPeriod(k)
    if (k !== 'custom') setRange(periodRange(k))
  }

  async function handleExport() {
    setExporting(true)
    try {
      await exportReport(groups, range, members.find(m => String(m.user_id) === person)?.full_name)
    } catch (e) {
      console.error('export dept-work report:', e)
      alert('Xuất Excel thất bại.')
    } finally { setExporting(false) }
  }

  const title = (r) => (
    <>
      {r.task.task_code && <span className="dw-code">{r.task.task_code}</span>}
      <button className="dw-link" onClick={() => navigate(link(r.task))}>{r.task.title}</button>
      {r.depth === 0 && r.task.parent_id && <div className="dw-parent-line">↳ Thuộc việc: {parentPath(r.task)}</div>}
    </>
  )

  return (
    <div className="dw-cap">
      <div className="dw-log-toolbar">
        <label>Kỳ báo cáo
          <select value={period} onChange={e => changePeriod(e.target.value)}>
            {REPORT_PERIODS.map(p => <option key={p.key} value={p.key}>{p.label}</option>)}
          </select>
        </label>
        {period === 'custom' ? (
          <div className="dw-period-range">
            <DateInput value={range.from} onChange={e => e.target.value && setRange({ ...range, from: e.target.value })} />
            <span>→</span>
            <DateInput value={range.to} onChange={e => e.target.value && setRange({ ...range, to: e.target.value })} />
          </div>
        ) : <span className="dw-period-label">{dmy(range.from)} → {dmy(range.to)}</span>}
        {canManage && (
          <label>Nhân viên
            <select value={person} onChange={e => setPerson(e.target.value)}>
              <option value="">Cả ban</option>
              {members.map(m => <option key={m.user_id} value={m.user_id}>{m.full_name}</option>)}
            </select>
          </label>
        )}
        <button type="button" className="add-btn dw-log-add hide-on-mobile" disabled={!groups || exporting} onClick={handleExport}>
          {exporting ? 'Đang xuất…' : 'Xuất Excel'}
        </button>
      </div>

      {badRange ? <p className="dash-empty">Ngày bắt đầu đang sau ngày kết thúc. Hãy chọn lại.</p>
        : data?.error ? <p className="dash-empty">{data.error}</p>
        : !groups ? <p className="dash-empty">Đang tải báo cáo...</p>
        : isMobile ? (
          <div className="dw-scroll-area dw-card-list">
            {groups.map(g => (
              <Fragment key={g.key}>
                <h3 className="dw-group-title">{g.title} ({g.count})</h3>
                {!g.rows.length && <p className="dw-period-label">Không có việc nào.</p>}
                {g.rows.map(r => (
                  <div key={r.task.id} className={`dw-task-card${r.context ? ' dw-context' : ''}`}
                    style={{ marginLeft: r.depth * 14 }} {...getRowProps(r)}>
                    <div>{title(r)}</div>
                    {r.state && <div className={r.state.late ? 'dw-stat-late' : ''}>{r.state.text}</div>}
                    <div className="dw-card-meta">
                      <span className="dw-chip">Bắt đầu: {dmy(r.task.start_date)}</span>
                      <span className="dw-chip">Hạn: {dmy(r.task.due_date) || '—'}</span>
                      {r.completedOn && <span className="dw-chip">Xong: {dmy(r.completedOn)}</span>}
                    </div>
                    <div className="dw-card-assignees">{assigneesSummary(r.task.assignees)}</div>
                    <Reports list={r.reports} />
                  </div>
                ))}
              </Fragment>
            ))}
          </div>
        ) : (
          <div className="dw-scroll-area">
            <table className="dw-table">
              <thead>
                <tr>
                  <th>STT</th><th>Công việc</th><th>Người nhận</th><th>Bắt đầu</th><th>Hạn</th>
                  <th>Hoàn thành</th><th>Tình trạng</th><th>Báo cáo trong kỳ</th>
                </tr>
              </thead>
              <tbody>
                {groups.map(g => (
                  <Fragment key={g.key}>
                    <tr className="dw-group-row"><td colSpan={8}>{g.title} ({g.count})</td></tr>
                    {!g.rows.length && <tr><td colSpan={8} className="dw-period-label">Không có việc nào.</td></tr>}
                    {g.rows.map(r => (
                      <tr key={r.task.id} className={r.context ? 'dw-context' : ''} {...getRowProps(r)}>
                        <td>{r.no}</td>
                        <td style={{ paddingLeft: 12 + r.depth * 28 }}>{title(r)}</td>
                        <td>{assigneesSummary(r.task.assignees)}</td>
                        <td>{dmy(r.task.start_date)}</td>
                        <td>{dmy(r.task.due_date) || '—'}</td>
                        <td>{dmy(r.completedOn)}</td>
                        <td className={r.state?.late ? 'dw-stat-late' : ''}>{r.state?.text}</td>
                        <td className="dw-rp-cell"><Reports list={r.reports} /></td>
                      </tr>
                    ))}
                  </Fragment>
                ))}
              </tbody>
            </table>
          </div>
        )}
      {copyMenu}
    </div>
  )
}
