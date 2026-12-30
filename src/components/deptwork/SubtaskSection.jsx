import { statusClass, assigneesSummary, awaitTitle } from './deptWorkUtils'
import { childrenOf, canAddChild } from './deptWorkTree'

// Mục "Việc con" trong ngăn chi tiết: danh sách việc con trực tiếp + nút thêm.
// `tasks` = các việc người dùng xem được (bảng việc đã tải).
export default function SubtaskSection({ task, tasks, currentUser, canManage, onOpenTask, onAddChild }) {
  const kids = childrenOf(tasks, task.id)
  const canAdd = canAddChild(task, currentUser?.id, canManage)
  if (!kids.length && !canAdd) return null
  return (
    <div className="dw-detail-section">
      <h4 className="dw-detail-title">
        Việc con{task.child_count > 0 && ` (xong ${task.child_done_count}/${task.child_count})`}
      </h4>
      {kids.length > 0 && (
        <ul className="dw-subtasks">
          {kids.map(k => (
            <li key={k.id}>
              <div className="dw-subtask-main">
                <button type="button" className="dw-link" onClick={() => onOpenTask(k.id)}>{k.title}</button>
                <span className="dw-subtask-who">{assigneesSummary(k.assignees)}</span>
              </div>
              {k.completion_pending && <span className="dw-await-mark" title={awaitTitle(k)}>⏳</span>}
              <span className={`dw-badge ${statusClass(k.status)}`}>{k.status}</span>
            </li>
          ))}
        </ul>
      )}
      {canAdd && <button type="button" className="dw-act-btn" onClick={() => onAddChild(task)}>+ Thêm việc con</button>}
    </div>
  )
}
