import { useState, useEffect, useCallback, Fragment } from 'react'
import { useSearchParams } from 'react-router-dom'
import { API } from '../../config/api'
import useIsMobile from '../contracts/useIsMobile'
import TaskBoardToolbar from './TaskBoardToolbar'
import DeptWorkTaskModal from './DeptWorkTaskModal'
import TaskDetailDrawer from './TaskDetailDrawer'
import TaskRejectDialog from '../contracts/TaskRejectDialog'
import {
  fmtDate, statusClass, priorityClass, isOverdue, assigneesSummary, awaitTitle,
  ENTRY_TYPE_LABEL, ENTRY_TYPE_CLASS,
} from './deptWorkUtils'
import { matchesSearch, periodRange, periodGroup, durationText } from './deptWorkFilters'

// Mục dòng thời gian mới nhất (chỉ đạo/quyết định hoặc báo cáo) — hiển thị gọn ngoài danh sách.
function LatestEntry({ entry }) {
  if (!entry) return null
  return (
    <div className="dw-latest-dir" title={entry.content}>
      <span className={`dw-tl-tag ${ENTRY_TYPE_CLASS[entry.entry_type] || ''}`}>
        {ENTRY_TYPE_LABEL[entry.entry_type] || entry.entry_type}
      </span>
      <span className="dw-latest-dir-text">{entry.content}</span>
      <span className="dw-latest-date">{fmtDate(entry.created_at)}</span>
    </div>
  )
}

const STATUS_OPTS = ['Chờ xử lý', 'Đang thực hiện', 'Hoàn thành', 'Hủy']

export default function TaskBoard({ currentUser, members, teams, canManage }) {
  const isMobile = useIsMobile()
  const [tasks, setTasks] = useState([])
  const [loading, setLoading] = useState(true)
  const [filter, setFilter] = useState('all')
  const [period, setPeriod] = useState('')          // '' = không lọc theo kỳ
  const [range, setRange] = useState(() => periodRange('week'))
  const [search, setSearch] = useState('')
  const [modalOpen, setModalOpen] = useState(false)
  const [editTask, setEditTask] = useState(null)
  const [detailId, setDetailId] = useState(null)
  const [rejectTask, setRejectTask] = useState(null)  // ≠ null = đang nhập lý do "chưa đạt"

  const load = useCallback(async () => {
    try { setTasks(await fetch(`${API}/dept-work/tasks`).then(r => r.json())) }
    catch (e) { console.error('load dept-work tasks:', e) }
    finally {
      setLoading(false)
      // Đồng bộ cảnh báo nền đỏ toàn trang (đọc xong → xóa cảnh báo ngay).
      window.dispatchEvent(new Event('deptwork:refresh-unread'))
    }
  }, [])

  // eslint-disable-next-line react-hooks/set-state-in-effect -- load() async: setState sau await
  useEffect(() => { load() }, [load])

  // Deep-link từ dashboard "Công việc của phòng": ?task=<id> → mở thẳng việc đó.
  const [searchParams, setSearchParams] = useSearchParams()
  useEffect(() => {
    const id = searchParams.get('task')
    if (!id) return
    // eslint-disable-next-line react-hooks/set-state-in-effect -- mở drawer một lần theo deep-link rồi xóa param ngay
    setDetailId(Number(id))
    searchParams.delete('task')
    setSearchParams(searchParams, { replace: true })
  }, [searchParams, setSearchParams])

  function changePeriod(key) {
    setPeriod(key)
    // "Khoảng ngày" bắt đầu từ khoảng đang xem để người dùng chỉnh tiếp.
    if (key && key !== 'custom') setRange(periodRange(key))
    if (key && filter === 'Chờ xử lý') setFilter('all')
  }

  // Không lọc kỳ: một danh sách. Có kỳ: hai nhóm đã xong / đang làm TRONG KỲ (việc xong sau
  // kỳ vẫn thuộc nhóm đang làm), bộ lọc trạng thái chọn nhóm nào được hiện.
  const found = tasks.filter(t => matchesSearch(t, search))
  const groups = (period
    ? [
        { key: 'done', status: 'Hoàn thành', title: 'Đã hoàn thành trong kỳ' },
        { key: 'doing', status: 'Đang thực hiện', title: 'Đang thực hiện trong kỳ' },
      ]
        .filter(g => filter === 'all' || filter === g.status)
        .map(g => ({ ...g, rows: found.filter(t => periodGroup(t, range) === g.key) }))
    : [{ key: 'all', rows: found.filter(t => filter === 'all' || t.status === filter) }]
  ).filter(g => g.rows.length)

  // Đổi trạng thái: head/deputy/admin, NGƯỜI ĐƯỢC GIAO (cả nhóm, không riêng nhóm trưởng)
  // hoặc người giao việc — khớp guard isTaskLeadOrHead ở backend.
  const canChangeStatus = (t) =>
    canManage
    || Number(t.created_by) === Number(currentUser?.id)
    || t.assignees?.some(a => Number(a.assignee_id) === Number(currentUser?.id))
  // Xác nhận / trả lại kết quả: người giao việc + trưởng/phó phòng + admin.
  const canConfirm = (t) => canManage || Number(t.created_by) === Number(currentUser?.id)

  // Trả về việc đã lưu (có id) để modal tải tệp đính kèm đang chờ; null nếu lỗi.
  async function handleSave(payload) {
    const url = editTask ? `${API}/dept-work/tasks/${editTask.id}` : `${API}/dept-work/tasks`
    const method = editTask ? 'PUT' : 'POST'
    try {
      const res = await fetch(url, { method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) })
      const data = await res.json()
      if (!res.ok) { alert(data.error || 'Lưu thất bại'); return null }
      return data
    } catch { alert('Có lỗi xảy ra.'); return null }
  }

  async function handleDelete(t) {
    if (!confirm(`Xóa công việc "${t.title}"?`)) return
    try {
      const res = await fetch(`${API}/dept-work/tasks/${t.id}`, { method: 'DELETE' })
      if (!res.ok) { const d = await res.json(); alert(d.error || 'Xóa thất bại'); return }
      setTasks(prev => prev.filter(x => x.id !== t.id))
    } catch { alert('Có lỗi xảy ra.') }
  }

  async function handleStatus(t, status) {
    try {
      const res = await fetch(`${API}/dept-work/tasks/${t.id}/status`, {
        method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ status }),
      })
      const data = await res.json()
      if (!res.ok) { alert(data.error || 'Đổi trạng thái thất bại'); return }
      setTasks(prev => prev.map(x => x.id === t.id ? data : x))
    } catch { alert('Có lỗi xảy ra.') }
  }

  // Xác nhận kết quả người thực hiện báo lên (chốt hoàn thành).
  async function handleConfirmDone(t) {
    try {
      const res = await fetch(`${API}/dept-work/tasks/${t.id}/completion/confirm`, { method: 'POST' })
      const data = await res.json()
      if (!res.ok) { alert(data.error || 'Xác nhận thất bại'); return }
      setTasks(prev => prev.map(x => x.id === t.id ? data : x))
    } catch { alert('Có lỗi xảy ra.') }
  }

  // Trả lại kèm lý do (bắt buộc) → việc về "Đang thực hiện", lý do vào dòng thời gian.
  async function handleRejectDone(reason) {
    const t = rejectTask
    if (!t) return false
    try {
      const res = await fetch(`${API}/dept-work/tasks/${t.id}/completion/reject`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ reason }),
      })
      const data = await res.json()
      if (!res.ok) { alert(data.error || 'Không gửi được'); return false }
      setTasks(prev => prev.map(x => x.id === t.id ? data : x))
      setRejectTask(null)
      return true
    } catch { alert('Có lỗi xảy ra.'); return false }
  }

  const openCreate = () => { setEditTask(null); setModalOpen(true) }
  const openEdit = (t) => { setEditTask(t); setModalOpen(true) }
  const openDetail = (t) => setDetailId(t.id)

  // Mở chi tiết → dòng thời gian tự ghi mốc đã đọc ở server. Xóa nền hổ phách thẻ/dòng việc
  // NGAY tại chỗ (không chờ đóng drawer) + ép cảnh báo nền đỏ toàn trang poll lại.
  const handleTaskRead = useCallback((taskId) => {
    setTasks(prev => prev.map(t =>
      (String(t.id) === String(taskId) && t.unread_count) ? { ...t, unread_count: 0 } : t))
    window.dispatchEvent(new Event('deptwork:refresh-unread'))
  }, [])

  function StatusCell({ t }) {
    return (
      <div className="dw-status-cell">
        {canChangeStatus(t) ? (
          <select className={`dw-status-select ${statusClass(t.status)}`} value={t.status} onChange={e => handleStatus(t, e.target.value)}>
            {STATUS_OPTS.map(s => <option key={s} value={s}>{s}</option>)}
          </select>
        ) : (
          <span className={`dw-badge ${statusClass(t.status)}`}>{t.status}</span>
        )}
        {/* Đã báo hoàn thành, chờ người giao việc chốt */}
        {t.completion_pending && (
          <span className="dw-await-wrap">
            <span className="dw-await-mark" title={awaitTitle(t)}>⏳ chờ xác nhận</span>
            {canConfirm(t) && (
              <>
                <button type="button" className="dw-await-btn ok" title="Xác nhận đã hoàn thành"
                  onClick={() => handleConfirmDone(t)}>✔</button>
                <button type="button" className="dw-await-btn no" title="Chưa đạt — yêu cầu làm lại"
                  onClick={() => setRejectTask(t)}>✘</button>
              </>
            )}
          </span>
        )}
      </div>
    )
  }

  if (loading) return <p className="dash-empty">Đang tải công việc...</p>

  return (
    <div className="dw-board">
      <TaskBoardToolbar
        isMobile={isMobile}
        filter={filter} onFilter={setFilter}
        period={period} onPeriod={changePeriod}
        range={range} onRange={setRange}
        search={search} onSearch={setSearch}
        onCreate={openCreate}
      />

      {groups.length === 0 ? (
        <p className="dash-empty">{tasks.length ? 'Không có công việc nào khớp bộ lọc.' : 'Chưa có công việc nào.'}</p>
      ) : isMobile ? (
        <div className="dw-card-list">
          {groups.map(g => (
            <Fragment key={g.key}>
            {g.title && <h3 className="dw-group-title">{g.title} ({g.rows.length})</h3>}
            {g.rows.map(t => (
            <div key={t.id} className={`dw-task-card${isOverdue(t) ? ' dw-overdue' : ''}${t.unread_count > 0 ? ' dw-has-unread' : ''}`} onClick={() => openDetail(t)}>
              <div className="dw-card-top">
                <span className="dw-card-title">
                  {t.unread_count > 0 && <span className="dw-unread-dot" title={`${t.unread_count} nội dung chưa đọc`} />}
                  {t.task_code && <span className="dw-code">{t.task_code}</span>}
                  {t.title}
                </span>
                <span className={`dw-badge ${statusClass(t.status)}`}>{t.status}</span>
                {/* Mobile: chỉ hiện dấu chờ; thao tác xác nhận làm trong khung chi tiết */}
                {t.completion_pending && <span className="dw-await-mark" title={awaitTitle(t)}>⏳</span>}
              </div>
              <div className="dw-card-meta">
                {t.origin === 'customer' && <span className="dw-badge dw-badge-cust">KH</span>}
                {t.team_name && <span className="dw-chip">{t.team_name}</span>}
                <span className={`dw-chip ${priorityClass(t.priority)}`}>{t.priority}</span>
                <span className="dw-chip">Bắt đầu: {fmtDate(t.start_date)}{durationText(t) && ` · ${durationText(t)}`}</span>
                <span className="dw-chip">Hạn: {fmtDate(t.due_date)}</span>
                {t.escalated && <span className="dw-badge dw-badge-esc">Đã đẩy cấp trên</span>}
              </div>
              <div className="dw-card-assignees">{assigneesSummary(t.assignees)}</div>
              <LatestEntry entry={t.latest_directive} />
              <LatestEntry entry={t.latest_report} />
            </div>
            ))}
            </Fragment>
          ))}
        </div>
      ) : (
        <div className="dw-table-wrap">
          <table className="dw-table">
            <thead>
              <tr>
                <th>Công việc</th><th>Người nhận</th><th>Ưu tiên</th><th>Bắt đầu</th><th>Hạn</th><th>Trạng thái</th>
                {canManage && <th>Thao tác</th>}
              </tr>
            </thead>
            <tbody>
              {groups.map(g => (
                <Fragment key={g.key}>
                {g.title && <tr className="dw-group-row"><td colSpan={canManage ? 7 : 6}>{g.title} ({g.rows.length})</td></tr>}
                {g.rows.map(t => (
                <tr key={t.id} className={`${isOverdue(t) ? 'dw-overdue' : ''}${t.unread_count > 0 ? ' dw-has-unread' : ''}`}>
                  <td>
                    {t.task_code && <span className="dw-code">{t.task_code}</span>}
                    <button className="dw-link" onClick={() => openDetail(t)}>
                      {t.unread_count > 0 && <span className="dw-unread-dot" title={`${t.unread_count} nội dung chưa đọc`} />}
                      {t.title}
                    </button>
                    <div className="dw-sub">
                      {t.origin === 'customer' && <span className="dw-badge dw-badge-cust">KH{t.customer_name ? `: ${t.customer_name}` : ''}</span>}
                      {t.team_name && <span className="dw-chip">{t.team_name}</span>}
                      {t.escalated && <span className="dw-badge dw-badge-esc">Đã đẩy cấp trên</span>}
                    </div>
                    <LatestEntry entry={t.latest_directive} />
                    <LatestEntry entry={t.latest_report} />
                  </td>
                  <td>{assigneesSummary(t.assignees)}</td>
                  <td><span className={`dw-chip ${priorityClass(t.priority)}`}>{t.priority}</span></td>
                  <td>{fmtDate(t.start_date)}<div className="dw-duration">{durationText(t)}</div></td>
                  <td>{fmtDate(t.due_date)}</td>
                  <td><StatusCell t={t} /></td>
                  {canManage && (
                    <td className="dw-actions">
                      <button className="edit-btn" onClick={() => openEdit(t)}>Sửa</button>
                      <button className="dw-del-btn" onClick={() => handleDelete(t)}>Xóa</button>
                    </td>
                  )}
                </tr>
                ))}
                </Fragment>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {detailId && (
        <TaskDetailDrawer
          taskId={detailId}
          currentUser={currentUser}
          canManage={canManage}
          members={members}
          onConfirmDone={handleConfirmDone}
          onRejectDone={(t) => { setDetailId(null); setRejectTask(t) }}
          onClose={() => { setDetailId(null); load() }}
          onEdit={(t) => { setDetailId(null); openEdit(t) }}
          onChanged={load}
          onRead={handleTaskRead}
        />
      )}

      {rejectTask && (
        <TaskRejectDialog
          task={rejectTask}
          onConfirm={handleRejectDone}
          onClose={() => setRejectTask(null)}
        />
      )}

      {modalOpen && (
        <DeptWorkTaskModal
          task={editTask}
          members={members}
          teams={teams}
          canManage={canManage}
          onSave={handleSave}
          onClose={() => { setModalOpen(false); setEditTask(null); load() }}
        />
      )}
    </div>
  )
}
