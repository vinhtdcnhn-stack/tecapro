import { useState, useEffect, useCallback, Fragment } from 'react'
import { useSearchParams } from 'react-router-dom'
import { API } from '../../config/api'
import useIsMobile from '../contracts/useIsMobile'
import TaskBoardToolbar from './TaskBoardToolbar'
import DeptWorkTaskModal from './DeptWorkTaskModal'
import TaskDetailDrawer from './TaskDetailDrawer'
import TaskRejectDialog from '../contracts/TaskRejectDialog'
import { TaskTableRow, TaskCard } from './TaskBoardRow'
import { matchesSearch, periodRange, periodGroup } from './deptWorkFilters'
import { treeRows, hideCollapsed, countWork } from './deptWorkTree'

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
  const [parentTask, setParentTask] = useState(null)  // ≠ null = đang tạo việc con của việc này
  const [collapsed, setCollapsed] = useState(() => new Set())  // id việc đang thu gọn việc con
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

  // Không lọc kỳ: một cây việc cha/con. Có kỳ: hai cây đã xong / đang làm TRONG KỲ (việc xong sau kỳ vẫn thuộc
  // nhóm đang làm), bộ lọc trạng thái chọn nhóm nào được hiện. Việc cha có thể đứng ở cả hai nhóm làm tiêu đề.
  const inSearch = (t) => matchesSearch(t, search)
  // Đang tìm kiếm thì luôn mở hết để không giấu mất kết quả.
  const isCollapsed = (r) => !search.trim() && collapsed.has(String(r.task.id))
  const tree = (match) => {
    const rows = treeRows(tasks, inSearch, match)
    return { count: countWork(rows), rows: hideCollapsed(rows, search.trim() ? new Set() : collapsed) }
  }
  const groups = (period
    ? [
        { key: 'done', status: 'Hoàn thành', title: 'Đã hoàn thành trong kỳ' },
        { key: 'doing', status: 'Đang thực hiện', title: 'Đang thực hiện trong kỳ' },
      ]
        .filter(g => filter === 'all' || filter === g.status)
        .map(g => ({ ...g, ...tree(t => periodGroup(t, range) === g.key) }))
    : [{ key: 'all', ...tree(t => filter === 'all' || t.status === filter) }]
  ).filter(g => g.rows.length)

  // Đổi trạng thái: head/deputy/admin, NGƯỜI ĐƯỢC GIAO (cả nhóm, không riêng nhóm trưởng)
  // người giao việc hoặc nhóm trưởng việc cha — khớp guard isTaskLeadOrHead ở backend.
  const canChangeStatus = (t) =>
    canManage || t.is_upper_lead
    || Number(t.created_by) === Number(currentUser?.id)
    || t.assignees?.some(a => Number(a.assignee_id) === Number(currentUser?.id))
  // Xác nhận / trả lại kết quả: người giao việc + nhóm trưởng việc cha + trưởng/phó phòng + admin.
  const canConfirm = (t) => canManage || t.is_upper_lead || Number(t.created_by) === Number(currentUser?.id)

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
      load()
    } catch { alert('Có lỗi xảy ra.') }
  }

  // Cập nhật ngay dòng vừa đổi rồi tải lại: việc con đổi trạng thái làm đổi số đếm (và có thể
  // cả trạng thái) của việc cha.
  function applySaved(data) {
    setTasks(prev => prev.map(x => x.id === data.id ? { ...x, ...data } : x))
    load()
  }

  async function handleStatus(t, status) {
    try {
      const res = await fetch(`${API}/dept-work/tasks/${t.id}/status`, {
        method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ status }),
      })
      const data = await res.json()
      if (!res.ok) { alert(data.error || 'Đổi trạng thái thất bại'); return }
      applySaved(data)
    } catch { alert('Có lỗi xảy ra.') }
  }

  // Xác nhận kết quả người thực hiện báo lên (chốt hoàn thành).
  async function handleConfirmDone(t) {
    try {
      const res = await fetch(`${API}/dept-work/tasks/${t.id}/completion/confirm`, { method: 'POST' })
      const data = await res.json()
      if (!res.ok) { alert(data.error || 'Xác nhận thất bại'); return }
      applySaved(data)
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
      applySaved(data)
      setRejectTask(null)
      return true
    } catch { alert('Có lỗi xảy ra.'); return false }
  }

  const openCreate = () => { setEditTask(null); setParentTask(null); setModalOpen(true) }
  const openAddChild = (parent) => { setDetailId(null); setEditTask(null); setParentTask(parent); setModalOpen(true) }
  const openEdit = (t) => { setEditTask(t); setParentTask(null); setModalOpen(true) }
  const openDetail = (t) => setDetailId(t.id)

  // Mở chi tiết → dòng thời gian tự ghi mốc đã đọc ở server. Xóa nền hổ phách thẻ/dòng việc
  // NGAY tại chỗ (không chờ đóng drawer) + ép cảnh báo nền đỏ toàn trang poll lại.
  const handleTaskRead = useCallback((taskId) => {
    setTasks(prev => prev.map(t =>
      (String(t.id) === String(taskId) && t.unread_count) ? { ...t, unread_count: 0 } : t))
    window.dispatchEvent(new Event('deptwork:refresh-unread'))
  }, [])

  const toggle = (id) => setCollapsed(prev => {
    const next = new Set(prev)
    if (!next.delete(String(id))) next.add(String(id))
    return next
  })
  const perms = { canManage, canChangeStatus, canConfirm }
  const actions = {
    onOpen: openDetail, onEdit: openEdit, onDelete: handleDelete, onToggle: toggle,
    onStatus: handleStatus, onConfirmDone: handleConfirmDone, onReject: setRejectTask,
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
            {g.title && <h3 className="dw-group-title">{g.title} ({g.count})</h3>}
            {g.rows.map(r => <TaskCard key={r.task.id} row={r} collapsed={isCollapsed(r)} actions={actions} />)}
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
                {g.title && <tr className="dw-group-row"><td colSpan={canManage ? 7 : 6}>{g.title} ({g.count})</td></tr>}
                {g.rows.map(r => <TaskTableRow key={r.task.id} row={r} collapsed={isCollapsed(r)} perms={perms} actions={actions} />)}
                </Fragment>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {detailId && (
        <TaskDetailDrawer
          key={detailId}
          taskId={detailId}
          tasks={tasks}
          onOpenTask={setDetailId}
          onAddChild={openAddChild}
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
          parent={parentTask}
          tasks={tasks}
          members={members}
          teams={teams}
          canManage={canManage}
          onSave={handleSave}
          onClose={() => {
            setModalOpen(false); setEditTask(null); load()
            // Thêm việc con xong quay lại chi tiết việc cha.
            if (parentTask) { setDetailId(parentTask.id); setParentTask(null) }
          }}
        />
      )}
    </div>
  )
}
