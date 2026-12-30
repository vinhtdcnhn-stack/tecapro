import DateInput from '../contracts/DateInput'
import { PERIODS } from './deptWorkFilters'
import { fmtDate } from './deptWorkUtils'

const STATUS_FILTERS = [
  { key: 'all', label: 'Tất cả' },
  { key: 'Chờ xử lý', label: 'Chờ xử lý' },
  { key: 'Đang thực hiện', label: 'Đang thực hiện' },
  { key: 'Hoàn thành', label: 'Hoàn thành' },
]

// Thanh công cụ của bảng việc: trạng thái + kỳ + tìm kiếm + nút thêm.
// Đang lọc theo kỳ thì khóa "Chờ xử lý" vì việc chưa bắt đầu không thuộc kỳ nào.
export default function TaskBoardToolbar({
  isMobile, filter, onFilter, period, onPeriod, range, onRange, count, search, onSearch, onCreate,
}) {
  const blocked = (key) => !!period && key === 'Chờ xử lý'
  const periodSelect = (
    <select className="dw-filter-select dw-period-select" value={period} aria-label="Lọc theo kỳ"
      onChange={e => onPeriod(e.target.value)}>
      {PERIODS.map(p => <option key={p.key} value={p.key}>{p.label}</option>)}
    </select>
  )
  return (
    <div className="dw-toolbar">
      {isMobile ? (
        // Mobile: tiêu đề gọn "CÔNG VIỆC" + ô chọn bộ lọc (thay 4 nút cho đỡ chiếm chỗ)
        <div className="dw-mobile-head">
          <h2 className="dw-mobile-title">CÔNG VIỆC</h2>
          <select className="dw-filter-select" value={filter} aria-label="Lọc theo trạng thái" onChange={e => onFilter(e.target.value)}>
            {STATUS_FILTERS.map(f => <option key={f.key} value={f.key} disabled={blocked(f.key)}>{f.label}</option>)}
          </select>
          {periodSelect}
        </div>
      ) : (
        <div className="dw-filters">
          {STATUS_FILTERS.map(f => (
            <button key={f.key} className={`dw-filter-btn ${filter === f.key ? 'active' : ''}`}
              disabled={blocked(f.key)} title={blocked(f.key) ? 'Việc chờ xử lý chưa bắt đầu nên không tính vào kỳ' : undefined}
              onClick={() => onFilter(f.key)}>{f.label}</button>
          ))}
          {periodSelect}
        </div>
      )}
      {period === 'custom' ? (
        <div className="dw-period-range">
          <DateInput value={range.from} onChange={e => e.target.value && onRange({ ...range, from: e.target.value })} />
          <span>→</span>
          <DateInput value={range.to} onChange={e => e.target.value && onRange({ ...range, to: e.target.value })} />
          <span className="dw-period-label">{count} việc</span>
        </div>
      ) : period ? (
        <span className="dw-period-label">{fmtDate(range.from)} → {fmtDate(range.to)} · {count} việc</span>
      ) : null}
      <input type="search" className="dw-search" value={search} onChange={e => onSearch(e.target.value)}
        placeholder="Tìm tên việc, mã, khách hàng, người nhận…" aria-label="Tìm công việc" />
      <button className="add-btn" onClick={onCreate}>+ Thêm công việc</button>
    </div>
  )
}
