import { NavLink } from 'react-router-dom'
import { TECHWORK_BASE, TECHWORK_ITEMS } from './techWorkNav'

// Sidebar (desktop) cho module Kỹ thuật. Trên mobile sidebar bị ẩn (App.css) → việc chọn
// mục do nút icon trên Header đảm nhiệm (TechWorkPage đăng ký qua useRegisterSectionNav).
export default function TechWorkSidebar({ canManage }) {
  const items = TECHWORK_ITEMS.filter(i => !i.manageOnly || canManage)
  return (
    <aside className="admin-sidebar techwork-sidebar">
      <div className="admin-sidebar-section">
        <div className="admin-sidebar-category">Công việc</div>
        <div className="admin-sidebar-items">
          {items.map(item => (
            <NavLink
              key={item.section}
              to={`${TECHWORK_BASE}/${item.section}`}
              className={({ isActive }) => `admin-sidebar-item${isActive ? ' active' : ''}`}
            >
              {item.label}
            </NavLink>
          ))}
        </div>
      </div>
    </aside>
  )
}
