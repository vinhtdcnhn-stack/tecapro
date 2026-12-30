import { useState, useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import Modal from '../common/Modal'
import { useCopyMenu } from '../common/useCopyMenu.jsx'
import useIsMobile from '../contracts/useIsMobile'
import { API } from '../../config/api'
import { DEPTWORK_BASE } from './deptWorkNav'
import { fmtDate } from './deptWorkUtils'

const COLS = [
  { key: 'total', label: 'Tổng' },
  { key: 'done', label: 'Đã xong' },
  { key: 'doing', label: 'Đang làm' },
  { key: 'waiting', label: 'Chờ xử lý' },
  { key: 'overdue', label: 'Quá hạn' },
]
const LABEL = Object.fromEntries(COLS.map(c => [c.key, c.label]))
const inCol = (t, col) => col === 'total' || (col === 'overdue' ? t.overdue : t.bucket === col)

// Thống kê số việc theo năm cho quản lý: tổng của ban + từng nhân viên. Bấm vào số để xem
// danh sách việc tương ứng, bấm tiếp vào việc để mở chi tiết ở Bảng công việc.
export default function StatsView() {
  const isMobile = useIsMobile()
  const navigate = useNavigate()
  const [year, setYear] = useState(null)        // null = năm nay (server quyết định)
  const [data, setData] = useState(null)
  const [error, setError] = useState('')
  const [picked, setPicked] = useState(null)    // { who, userId, col }

  useEffect(() => {
    let alive = true
    fetch(`${API}/dept-work/stats${year ? `?year=${year}` : ''}`)
      .then(async r => {
        const d = await r.json()
        if (!alive) return
        if (r.ok) { setData(d); setError('') } else setError(d.error || 'Không tải được thống kê.')
      })
      .catch(() => { if (alive) setError('Không tải được thống kê.') })
    return () => { alive = false }
  }, [year])

  const { getRowProps, copyMenu } = useCopyMenu(
    (r) => `📌 Công việc năm ${data?.year} — ${r.full_name}: ${COLS.map(c => `${c.label.toLowerCase()} ${r[c.key]}`).join(', ')}`,
    (r) => r.full_name,
  )

  if (error) return <p className="dash-empty">{error}</p>
  if (!data) return <p className="dash-empty">Đang tải thống kê...</p>

  const years = []
  for (let y = data.this_year; y >= data.first_year; y--) years.push(y)
  const rows = data.unassigned.total
    ? [...data.rows, { user_id: 'none', full_name: 'Chưa giao ai', ...data.unassigned }]
    : data.rows

  // userId null = cả ban; 'none' = việc chưa giao ai.
  const tasksOf = ({ userId, col }) => data.tasks.filter(t => inCol(t, col) && (
    userId == null || (userId === 'none' ? !t.assignees.length : t.assignees.some(a => a.user_id === userId))
  ))
  const num = (r, col, userId, who) => (
    r[col] > 0
      ? <button type="button" className={`dw-stat-num${col === 'overdue' ? ' late' : ''}`}
          title={`Xem danh sách: ${who} — ${LABEL[col]}`} onClick={() => setPicked({ who, userId, col })}>{r[col]}</button>
      : <span className="dw-stat-zero">0</span>
  )
  const list = picked ? tasksOf(picked) : []

  return (
    <div className="dw-cap">
      <div className="dw-log-toolbar">
        <label>Năm
          <select value={data.year} onChange={e => setYear(Number(e.target.value))}>
            {years.map(y => <option key={y} value={y}>{y}</option>)}
          </select>
        </label>
      </div>

      <div className="dw-scroll-area">
        <div className="dw-stat-cards">
          {COLS.map(c => (
            <div key={c.key} className="dw-stat-card">
              <span>{c.key === 'total' ? 'Tổng số việc của ban' : c.label}</span>
              {num(data.total, c.key, null, 'Cả ban')}
              {c.key === 'total' && data.total.subtasks > 0 && <small>trong đó {data.total.subtasks} việc con</small>}
            </div>
          ))}
        </div>

        {isMobile ? (
          <div className="dw-cap-cards">
            {rows.map(r => (
              <div key={r.user_id} className="dw-cap-card" {...getRowProps(r)}>
                <div className="dw-cap-card-top"><strong>{r.full_name}</strong></div>
                <div className="dw-cap-card-grid">
                  {COLS.map(c => [
                    <span key={`${c.key}-l`}>{c.label}</span>,
                    <b key={`${c.key}-n`}>{num(r, c.key, r.user_id, r.full_name)}</b>,
                  ])}
                </div>
              </div>
            ))}
          </div>
        ) : (
          <table className="dw-table dw-cap-table">
            <thead>
              <tr><th>Nhân viên</th>{COLS.map(c => <th key={c.key} className="num">{c.label}</th>)}</tr>
            </thead>
            <tbody>
              {rows.map(r => (
                <tr key={r.user_id} {...getRowProps(r)}>
                  <td>{r.full_name}</td>
                  {COLS.map(c => <td key={c.key} className="num">{num(r, c.key, r.user_id, r.full_name)}</td>)}
                </tr>
              ))}
            </tbody>
          </table>
        )}

        <ul className="dw-stat-notes">
          <li>Một việc giao nhiều người được tính cho từng người, còn tổng của ban chỉ đếm một lần. Vì vậy cộng cột nhân viên có thể lớn hơn tổng.</li>
          <li>Việc cha và mỗi việc con đều đếm là một việc, tính cho người nhận của chính việc đó.</li>
          <li>Việc kéo dài qua nhiều năm được tính ở mỗi năm có làm. Không tính việc đã Hủy.</li>
          <li>Năm đã qua tính theo tình trạng cuối năm đó: việc sang năm sau mới xong thì vẫn là đang làm.</li>
          <li>Quá hạn là phần nằm trong Đang làm và Chờ xử lý, không phải nhóm riêng.</li>
        </ul>
      </div>

      {picked && (
        <Modal onClose={() => setPicked(null)} labelledBy="dw-stat-title" width="760px" className="dw-task-modal">
          <div className="modal-header">
            <h2 id="dw-stat-title">{picked.who} — {LABEL[picked.col]} năm {data.year} ({list.length})</h2>
            <button className="close-btn" onClick={() => setPicked(null)} aria-label="Đóng">✕</button>
          </div>
          <div className="modal-body dw-stat-list">
            <table className="dw-table">
              <thead><tr><th>Công việc</th><th>Người nhận</th><th>Bắt đầu</th><th>Hạn</th><th>Hoàn thành</th></tr></thead>
              <tbody>
                {list.map(t => (
                  <tr key={t.id}>
                    <td>
                      {t.task_code && <span className="dw-code">{t.task_code}</span>}
                      <button className="dw-link" onClick={() => navigate(`${DEPTWORK_BASE}/board?task=${t.id}`)}>{t.title}</button>
                    </td>
                    <td>{t.assignees.map(a => a.full_name).join(', ') || 'Chưa giao'}</td>
                    <td>{fmtDate(t.start_date)}</td>
                    <td className={t.overdue ? 'dw-stat-late' : ''}>{fmtDate(t.due_date)}</td>
                    <td>{fmtDate(t.completed_on)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </Modal>
      )}
      {copyMenu}
    </div>
  )
}
