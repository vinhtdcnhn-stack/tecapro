import {
  fmtDate, statusClass, priorityClass, isOverdue, assigneesSummary, awaitTitle,
  ENTRY_TYPE_LABEL, ENTRY_TYPE_CLASS,
} from './techWorkUtils'
import { durationText } from './techWorkFilters'
import { parentPath, statusHidden } from './techWorkTree'

const STATUS_OPTS = ['Chờ xử lý', 'Đang thực hiện', 'Hoàn thành', 'Hủy']

// Mục dòng thời gian mới nhất (chỉ đạo/quyết định hoặc báo cáo) — hiển thị gọn ngoài danh sách.
function LatestEntry({ entry }) {
  if (!entry) return null
  return (
    <div className="tw-latest-dir" title={entry.content}>
      <span className={`tw-tl-tag ${ENTRY_TYPE_CLASS[entry.entry_type] || ''}`}>
        {ENTRY_TYPE_LABEL[entry.entry_type] || entry.entry_type}
      </span>
      <span className="tw-latest-dir-text">{entry.content}</span>
      <span className="tw-latest-date">{fmtDate(entry.created_at)}</span>
    </div>
  )
}

const UnreadDot = ({ t }) => t.unread_count > 0
  && <span className="tw-unread-dot" title={`${t.unread_count} nội dung chưa đọc`} />

// Nút thu/mở việc con (chỉ khi cây đang hiện việc con).
function Toggle({ row, collapsed, onToggle }) {
  if (!row.hasKids) return null
  const label = collapsed ? 'Mở việc con' : 'Thu gọn việc con'
  return (
    <button type="button" className="tw-tree-toggle" title={label} aria-label={label} aria-expanded={!collapsed}
      onClick={e => { e.stopPropagation(); onToggle(row.task.id) }}>{collapsed ? '▸' : '▾'}</button>
  )
}

const ChildCount = ({ t }) => t.child_count > 0
  && <span className="tw-chip" title="Số việc con đã xong / tổng số việc con">Việc con {t.child_done_count}/{t.child_count}</span>

// Việc con đứng riêng (không nằm dưới việc cha trên màn hình) thì ghi rõ thuộc việc nào.
const ParentLine = ({ row }) => row.depth === 0 && row.task.parent_id
  && <div className="tw-parent-line">↳ Thuộc việc: {parentPath(row.task)}</div>

function StatusCell({ t, perms, actions }) {
  if (statusHidden(t)) return null
  return (
    <div className="tw-status-cell">
      {perms.canChangeStatus(t) ? (
        <select className={`tw-status-select ${statusClass(t.status)}`} value={t.status} onChange={e => actions.onStatus(t, e.target.value)}>
          {STATUS_OPTS.map(s => <option key={s} value={s}>{s}</option>)}
        </select>
      ) : (
        <span className={`tw-badge ${statusClass(t.status)}`}>{t.status}</span>
      )}
      {/* Đã báo hoàn thành, chờ người giao việc chốt */}
      {t.completion_pending && (
        <span className="tw-await-wrap">
          <span className="tw-await-mark" title={awaitTitle(t)}>⏳ chờ xác nhận</span>
          {perms.canConfirm(t) && (
            <>
              <button type="button" className="tw-await-btn ok" title="Xác nhận đã hoàn thành"
                onClick={() => actions.onConfirmDone(t)}>✔</button>
              <button type="button" className="tw-await-btn no" title="Chưa đạt — yêu cầu làm lại"
                onClick={() => actions.onReject(t)}>✘</button>
            </>
          )}
        </span>
      )}
    </div>
  )
}

const stateClass = (row) => `${isOverdue(row.task) ? ' tw-overdue' : ''}${row.task.unread_count > 0 ? ' tw-has-unread' : ''}${row.context ? ' tw-context' : ''}`

// Một dòng của bảng việc (desktop). row = { task, depth, context, hasKids } từ treeRows().
export function TaskTableRow({ row, collapsed, perms, actions }) {
  const t = row.task
  return (
    <tr className={stateClass(row)}>
      <td>
        <div className="tw-tree-cell" style={{ paddingLeft: row.depth * 34 }}>
          {row.depth > 0 && !row.hasKids && <span className="tw-tree-branch" aria-hidden="true">↳</span>}
          <Toggle row={row} collapsed={collapsed} onToggle={actions.onToggle} />
          <div className="tw-tree-main">
            {t.task_code && <span className="tw-code">{t.task_code}</span>}
            <button className="tw-link" onClick={() => actions.onOpen(t)}><UnreadDot t={t} />{t.title}</button>
            <ParentLine row={row} />
            <div className="tw-sub">
              <ChildCount t={t} />
              {t.origin === 'customer' && <span className="tw-badge tw-badge-cust">KH{t.customer_name ? `: ${t.customer_name}` : ''}</span>}
              {t.team_name && <span className="tw-chip">{t.team_name}</span>}
              {t.escalated && <span className="tw-badge tw-badge-esc">Đã đẩy cấp trên</span>}
            </div>
            <LatestEntry entry={t.latest_directive} />
            <LatestEntry entry={t.latest_report} />
          </div>
        </div>
      </td>
      <td>{assigneesSummary(t.assignees)}</td>
      <td><span className={`tw-chip ${priorityClass(t.priority)}`}>{t.priority}</span></td>
      <td>{fmtDate(t.start_date)}<div className="tw-duration">{durationText(t)}</div></td>
      <td>{fmtDate(t.due_date)}</td>
      <td><StatusCell t={t} perms={perms} actions={actions} /></td>
      {perms.canManage && (
        <td className="tw-actions">
          <button className="edit-btn" onClick={() => actions.onEdit(t)}>Sửa</button>
          <button className="tw-del-btn" onClick={() => actions.onDelete(t)}>Xóa</button>
        </td>
      )}
    </tr>
  )
}

// Một thẻ việc (mobile); việc con thụt vào dưới việc cha.
export function TaskCard({ row, collapsed, actions }) {
  const t = row.task
  return (
    <div className={`tw-task-card${stateClass(row)}`} style={{ marginLeft: row.depth * 14 }} onClick={() => actions.onOpen(t)}>
      <div className="tw-card-top">
        <span className="tw-card-title">
          <Toggle row={row} collapsed={collapsed} onToggle={actions.onToggle} />
          <UnreadDot t={t} />
          {t.task_code && <span className="tw-code">{t.task_code}</span>}
          {t.title}
        </span>
        {!statusHidden(t) && <span className={`tw-badge ${statusClass(t.status)}`}>{t.status}</span>}
        {/* Mobile: chỉ hiện dấu chờ; thao tác xác nhận làm trong khung chi tiết */}
        {t.completion_pending && <span className="tw-await-mark" title={awaitTitle(t)}>⏳</span>}
      </div>
      <ParentLine row={row} />
      <div className="tw-card-meta">
        <ChildCount t={t} />
        {t.origin === 'customer' && <span className="tw-badge tw-badge-cust">KH</span>}
        {t.team_name && <span className="tw-chip">{t.team_name}</span>}
        <span className={`tw-chip ${priorityClass(t.priority)}`}>{t.priority}</span>
        <span className="tw-chip">Bắt đầu: {fmtDate(t.start_date)}{durationText(t) && ` · ${durationText(t)}`}</span>
        <span className="tw-chip">Hạn: {fmtDate(t.due_date)}</span>
        {t.escalated && <span className="tw-badge tw-badge-esc">Đã đẩy cấp trên</span>}
      </div>
      <div className="tw-card-assignees">{assigneesSummary(t.assignees)}</div>
      <LatestEntry entry={t.latest_directive} />
      <LatestEntry entry={t.latest_report} />
    </div>
  )
}
