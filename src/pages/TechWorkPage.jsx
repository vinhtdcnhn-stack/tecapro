import { useParams, Navigate } from 'react-router-dom'
import { useAuth } from '../context/AuthContext'
import { usePermission } from '../hooks/usePermission'
import { useTechTeams, useTechMembers } from '../lib/queries'
import { useRegisterSectionNav } from '../context/SectionNavContext'
import TechWorkSidebar from '../components/techwork/TechWorkSidebar'
import { TECHWORK_BASE, TECHWORK_ITEMS } from '../components/techwork/techWorkNav'
import TaskBoard from '../components/techwork/TaskBoard'
import WorkLogView from '../components/techwork/WorkLogView'
import CapacityReport from '../components/techwork/CapacityReport'
import ReportView from '../components/techwork/ReportView'
import StatsView from '../components/techwork/StatsView'
import { canManageTechWork } from '../components/techwork/techWorkUtils'
import '../components/techwork/TechWork.css'

export default function TechWorkPage() {
  const { user } = useAuth()
  const { has } = usePermission()
  const { section } = useParams()
  const { data: teams = [] } = useTechTeams()
  const { data: members = [] } = useTechMembers()

  // RBAC chỉ gate "vào module" (admin fail-open). Bên trong (tab sidebar nào hiện, quyền quản
  // lý) theo hardcode: tab Thống kê chỉ quản lý thấy, các tab còn lại ai vào cũng thấy; canManageTechWork lo phần quản lý.
  const canView = has('module.techwork.view')
  const canManage = canManageTechWork(user)
  const validSection = TECHWORK_ITEMS.some(i => i.section === section && (!i.manageOnly || canManage))

  // Đăng ký thanh chọn mục cho Header (nút icon hiện trên mobile — thay sidebar bị ẩn).
  // Gọi vô điều kiện (Rules of Hooks); truyền null khi không ở màn hợp lệ.
  useRegisterSectionNav(
    canView && validSection
      ? {
          base: TECHWORK_BASE,
          current: section,
          items: TECHWORK_ITEMS
            .filter(i => !i.manageOnly || canManage)
            .map(i => ({ label: i.label, value: i.section })),
        }
      : null
  )

  if (!canView) return <Navigate to="/" replace />
  if (!validSection) return <Navigate to="/cong-viec/ky-thuat/board" replace />

  return (
    <main className="page admin-page">
      <div className="admin-layout">
        <TechWorkSidebar canManage={canManage} />
        <section className="content-area">
          {section === 'board' && (
            <>
              {/* Tiêu đề đầy đủ chỉ hiện trên desktop; mobile dùng tiêu đề gọn "CÔNG VIỆC" trong toolbar của TaskBoard */}
              <h2 className="section-title tw-board-title">CÔNG VIỆC — KỸ THUẬT</h2>
              <TaskBoard currentUser={user} members={members} teams={teams} canManage={canManage} />
            </>
          )}
          {section === 'report' && (
            <>
              <h2 className="section-title">BÁO CÁO CÔNG VIỆC</h2>
              <ReportView members={members} canManage={canManage} />
            </>
          )}
          {section === 'logs' && (
            <>
              <h2 className="section-title">NHẬT KÝ CÔNG VIỆC</h2>
              <WorkLogView currentUser={user} members={members} canManage={canManage} />
            </>
          )}
          {section === 'capacity' && (
            <>
              <h2 className="section-title">NĂNG LỰC</h2>
              <CapacityReport canManage={canManage} />
            </>
          )}
          {section === 'stats' && (
            <>
              <h2 className="section-title">THỐNG KÊ CÔNG VIỆC</h2>
              <StatsView />
            </>
          )}
        </section>
      </div>
    </main>
  )
}
