import { useState, useEffect, useCallback, useRef } from 'react'
import Modal from '../common/Modal'
import Linkify from '../common/Linkify'
import { Field } from '../contracts/MobileEditSheet'
import HandoffModal from './HandoffModal'
import TaskTimeline from './TaskTimeline'
import SubtaskSection from './SubtaskSection'
import { parentPath } from './techWorkTree'
import { API, API_BASE } from '../../config/api'
import { fmtDate, ACCEPT_LABEL } from './techWorkUtils'
import { durationText } from './techWorkFilters'

const fmtSize = (b) => !b ? '' : b < 1024 ? `${b} B` : b < 1048576 ? `${(b / 1024).toFixed(1)} KB` : `${(b / 1048576).toFixed(1)} MB`

// Ngăn xem chi tiết việc: thông tin, người nhận (★ nhóm trưởng + trạng thái nhận), đính kèm.
// Desktop = drawer phải; mobile = toàn màn hình (CSS).
export default function TaskDetailDrawer({
  taskId, currentUser, canManage, members = [], tasks = [], onOpenTask, onAddChild,
  onConfirmDone, onRejectDone, onClose, onEdit, onChanged, onRead,
}) {
  const [task, setTask] = useState(null)
  const [loadError, setLoadError] = useState('')
  const [atts, setAtts] = useState([])
  const [uploading, setUploading] = useState(false)
  const [handoffOpen, setHandoffOpen] = useState(false)
  const [escalateOpen, setEscalateOpen] = useState(false)
  const [escalateNote, setEscalateNote] = useState('')
  const fileRef = useRef(null)

  const load = useCallback(async () => {
    try {
      const [t, a] = await Promise.all([
        fetch(`${API}/tech-work/tasks/${taskId}`).then(async r => {
          const d = await r.json().catch(() => ({}))
          // Vd mở link việc của người khác → 403: báo rõ thay vì treo "Đang tải...".
          setLoadError(r.ok ? '' : d.error || 'Không tải được công việc.')
          return r.ok ? d : null
        }),
        fetch(`${API}/tech-work/tasks/${taskId}/attachments`).then(r => r.ok ? r.json() : []),
      ])
      setTask(t)
      setAtts(Array.isArray(a) ? a : [])
    } catch (e) { console.error('load task detail:', e) }
  }, [taskId])

  // eslint-disable-next-line react-hooks/set-state-in-effect -- async: setState sau await
  useEffect(() => { load() }, [load])

  // Lượt giao đang active của user hiện tại (pending = đang được chuyển tới; accepted = đang giữ).
  const myAsg = task?.assignees?.find(a => a.assignee_id === currentUser?.id)
  const isCreator = Number(task?.created_by) === Number(currentUser?.id)
  // Được upload nếu là head/deputy/admin, người đang được giao hoặc người tạo việc.
  const canUpload = canManage || !!myAsg || isCreator
  // Xác nhận / trả lại kết quả: trưởng-phó phòng, admin, nhóm trưởng việc cha, hoặc chính người giao việc.
  const canConfirm = canManage || !!task?.is_upper_lead || isCreator
  // Người làm việc con chỉ biết tên việc cha; bấm mở được khi việc cha có trong danh sách của mình.
  const canOpenParent = tasks.some(t => String(t.id) === String(task?.parent_id))

  async function postAction(path, body) {
    try {
      const opt = body
        ? { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }
        : { method: 'POST' }
      const res = await fetch(`${API}${path}`, opt)
      const d = await res.json().catch(() => ({}))
      if (!res.ok) { alert(d.error || 'Thao tác thất bại'); return false }
      await load(); onChanged?.()
      return true
    } catch { alert('Có lỗi xảy ra.'); return false }
  }

  const doAccept = () => postAction(`/tech-work/assignments/${myAsg.id}/accept`)
  const doReject = async () => { if (confirm('Từ chối việc được chuyển cho bạn?')) await postAction(`/tech-work/assignments/${myAsg.id}/reject`) }
  const doHandoff = (toUserId, note) => postAction(`/tech-work/assignments/${myAsg.id}/handoff`, { to_user_id: toUserId, note })
  const doResolve = () => postAction(`/tech-work/tasks/${taskId}/escalate-resolve`)
  async function doEscalate() {
    const ok = await postAction(`/tech-work/tasks/${taskId}/escalate`, { note: escalateNote.trim() || null })
    if (ok) { setEscalateOpen(false); setEscalateNote('') }
  }

  async function handleUpload(e) {
    const file = e.target.files?.[0]
    if (!file) return
    setUploading(true)
    try {
      const fd = new FormData()
      fd.append('file', file)
      const res = await fetch(`${API}/tech-work/tasks/${taskId}/attachments`, { method: 'POST', body: fd })
      if (!res.ok) { const d = await res.json().catch(() => ({})); alert(d.error || 'Tải lên thất bại') }
      else { await load(); onChanged?.() }
    } catch { alert('Có lỗi khi tải lên.') }
    finally { setUploading(false); if (fileRef.current) fileRef.current.value = '' }
  }

  async function handleDeleteAtt(att) {
    if (!confirm(`Xóa tệp "${att.file_name}"?`)) return
    try {
      const res = await fetch(`${API}/tech-work/task-attachments/${att.id}`, { method: 'DELETE' })
      if (!res.ok) { const d = await res.json().catch(() => ({})); alert(d.error || 'Xóa thất bại'); return }
      await load(); onChanged?.()
    } catch { alert('Có lỗi khi xóa.') }
  }

  return (
    <Modal onClose={onClose} overlayClassName="tw-drawer-overlay" contentClassName="tw-drawer-panel" labelledBy="tw-drawer-title">
      <div className="tw-drawer-header">
        <h3 id="tw-drawer-title">{task?.title || 'Chi tiết công việc'}</h3>
        <button className="close-btn" onClick={onClose} aria-label="Đóng">✕</button>
      </div>

      {!task ? (
        <div className="tw-drawer-body"><p className="dash-empty">{loadError || 'Đang tải...'}</p></div>
      ) : (
        <div className="tw-drawer-body">
          {(myAsg || (canManage && task.escalated)) && (
            <div className="tw-action-area">
              {myAsg?.accept_state === 'pending' && (
                <div className="tw-action-bar tw-action-pending">
                  <span>📥 Bạn được chuyển việc này:</span>
                  <button className="save-btn" onClick={doAccept}>Chấp nhận</button>
                  <button className="tw-del-btn" onClick={doReject}>Từ chối</button>
                </div>
              )}
              {myAsg?.accept_state === 'accepted' && (
                <div className="tw-action-bar">
                  <button className="tw-act-btn" onClick={() => setHandoffOpen(true)}>↪ Chuyển việc</button>
                  {!task.escalated && <button className="tw-act-btn tw-act-warn" onClick={() => setEscalateOpen(true)}>⬆ Đẩy cấp trên</button>}
                </div>
              )}
              {canManage && task.escalated && (
                <div className="tw-action-bar">
                  <button className="tw-act-btn" onClick={doResolve}>✓ Đã xử lý (gỡ cờ đẩy)</button>
                </div>
              )}
            </div>
          )}

          <dl className="tw-detail-grid">
            {task.parent_id && (
              <>
                <dt>Thuộc việc</dt>
                <dd>{canOpenParent
                  ? <button type="button" className="tw-link" onClick={() => onOpenTask(task.parent_id)}>{parentPath(task)}</button>
                  : parentPath(task)}</dd>
              </>
            )}
            <dt>Người giao</dt><dd>{task.created_by_name || '—'}</dd>
            {task.task_code && <><dt>Mã đầu việc</dt><dd>{task.task_code}</dd></>}
            <dt>Ngày bắt đầu</dt><dd>{fmtDate(task.start_date)}{durationText(task) && ` (${durationText(task)})`}</dd>
            <dt>Hạn hoàn thành</dt><dd>{fmtDate(task.due_date)}</dd>
          </dl>

          {/* Đã báo hoàn thành, chờ người giao việc (hoặc trưởng/phó phòng) chốt */}
          {task.completion_pending && (
            <div className="task-await-panel">
              <div className="task-await-panel-text">
                ⏳ <strong>{task.completion_requested_by_name || 'Người thực hiện'}</strong> đã báo hoàn thành
                {task.completion_requested_at ? ` lúc ${new Date(task.completion_requested_at).toLocaleString('vi-VN')}` : ''}.
                {canConfirm
                  ? ' Bạn hãy kiểm tra rồi xác nhận, hoặc trả lại kèm lý do.'
                  : ' Đang chờ người giao việc xác nhận.'}
              </div>
              {canConfirm && (
                <div className="task-await-panel-actions">
                  <button type="button" className="task-await-panel-btn ok"
                    onClick={async () => { await onConfirmDone?.(task); load(); onChanged?.() }}>
                    ✔ Xác nhận hoàn thành
                  </button>
                  <button type="button" className="task-await-panel-btn no" onClick={() => onRejectDone?.(task)}>
                    ✘ Chưa đạt
                  </button>
                </div>
              )}
            </div>
          )}
          {!task.completion_pending && Number(task.completion_reject_count) > 0 && task.completion_reject_reason && (
            <div className="task-reject-note">
              ❌ Bị trả lại {task.completion_reject_count} lần. Lý do gần nhất: <strong>{task.completion_reject_reason}</strong>
            </div>
          )}

          {task.description && <Section title="Mô tả"><p className="tw-pre"><Linkify text={task.description} onNavigate={onClose} /></p></Section>}

          <SubtaskSection
            task={task} tasks={tasks} currentUser={currentUser} canManage={canManage}
            onOpenTask={onOpenTask} onAddChild={onAddChild}
          />

          <Section title={`Người nhận (${task.assignees?.length || 0})`}>
            {task.assignees?.length ? (
              <ul className="tw-assignee-view">
                {task.assignees.map(a => (
                  <li key={a.id}>
                    {a.is_lead && <span className="tw-lead-tag">★ Nhóm trưởng</span>}
                    <span>{a.assignee_name}</span>
                    {a.accept_state !== 'accepted' && <span className="tw-accept-tag">{ACCEPT_LABEL[a.accept_state]}</span>}
                  </li>
                ))}
              </ul>
            ) : <p className="dash-empty">Chưa giao cho ai.</p>}
          </Section>

          <Section title={`Tài liệu đính kèm (${atts.length})`}>
            <div className="tw-att-list">
              {atts.map(att => (
                <div key={att.id} className="tw-att-item">
                  <a href={`${API_BASE}${att.file_path}`} target="_blank" rel="noreferrer" className="tw-att-name" title={att.file_name}>📎 {att.file_name}</a>
                  <span className="tw-att-size">{fmtSize(att.file_size)}</span>
                  {(canManage || att.uploaded_by === currentUser?.id) && (
                    <button className="tw-att-del" onClick={() => handleDeleteAtt(att)} title="Xóa">✕</button>
                  )}
                </div>
              ))}
              {atts.length === 0 && <p className="dash-empty">Chưa có tài liệu.</p>}
            </div>
            {canUpload && (
              <label className="tw-att-add">
                {uploading ? 'Đang tải lên…' : '+ Thêm tệp'}
                <input ref={fileRef} type="file" style={{ display: 'none' }} onChange={handleUpload} disabled={uploading} />
              </label>
            )}
          </Section>

          <TaskTimeline
            taskId={taskId}
            task={task}
            currentUser={currentUser}
            canManage={canManage}
            onChanged={onChanged}
            onRead={onRead}
          />
        </div>
      )}

      {canManage && task && (
        <div className="tw-drawer-footer">
          <button className="cancel-btn" onClick={onClose}>Đóng</button>
          <button className="save-btn" onClick={() => onEdit(task)}>Sửa công việc</button>
        </div>
      )}

      {handoffOpen && (
        <HandoffModal
          members={members}
          excludeIds={task?.assignees?.map(a => a.assignee_id) || []}
          onSubmit={doHandoff}
          onClose={() => setHandoffOpen(false)}
        />
      )}
      {escalateOpen && (
        <Modal onClose={() => setEscalateOpen(false)} labelledBy="tw-esc-title" width="440px">
          <div className="modal-header">
            <h2 id="tw-esc-title">Đẩy việc lên cấp trên</h2>
            <button className="close-btn" onClick={() => setEscalateOpen(false)} aria-label="Đóng">✕</button>
          </div>
          <div className="modal-body tw-modal-body">
            <Field label="Lý do / vướng mắc">
              <textarea value={escalateNote} onChange={e => setEscalateNote(e.target.value)} placeholder="Vì sao cần trưởng/phó phòng xử lý..." />
            </Field>
          </div>
          <div className="modal-footer">
            <button className="cancel-btn" onClick={() => setEscalateOpen(false)}>Hủy</button>
            <button className="save-btn" onClick={doEscalate}>Đẩy lên</button>
          </div>
        </Modal>
      )}
    </Modal>
  )
}

function Section({ title, children }) {
  return (
    <div className="tw-detail-section">
      <h4 className="tw-detail-title">{title}</h4>
      {children}
    </div>
  )
}
