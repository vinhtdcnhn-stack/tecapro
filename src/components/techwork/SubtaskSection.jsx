import { statusClass, assigneesSummary, awaitTitle } from './techWorkUtils'
import { childrenOf, canAddChild } from './techWorkTree'

// Mục "Việc con" trong ngăn chi tiết: danh sách việc con trực tiếp + nút thêm.
// `tasks` = các việc người dùng xem được (bảng việc đã tải).
export default function SubtaskSection({ task, tasks, currentUser, canManage, onOpenTask, onAddChild }) {
  const kids = childrenOf(tasks, task.id)
  const canAdd = canAddChild(task, currentUser?.id, canManage)
  if (!kids.length && !canAdd) return null
  return (
    <div className="tw-detail-section">
      <h4 className="tw-detail-title">
        Việc con{task.child_count > 0 && ` (xong ${task.child_done_count}/${task.child_count})`}
      </h4>
      {kids.length > 0 && (
        <ul className="tw-subtasks">
          {kids.map(k => (
            <li key={k.id}>
              <div className="tw-subtask-main">
                <button type="button" className="tw-link" onClick={() => onOpenTask(k.id)}>{k.title}</button>
                <span className="tw-subtask-who">{assigneesSummary(k.assignees)}</span>
              </div>
              {k.completion_pending && <span className="tw-await-mark" title={awaitTitle(k)}>⏳</span>}
              <span className={`tw-badge ${statusClass(k.status)}`}>{k.status}</span>
            </li>
          ))}
        </ul>
      )}
      {canAdd && <button type="button" className="tw-act-btn" onClick={() => onAddChild(task)}>+ Thêm việc con</button>}
    </div>
  )
}
