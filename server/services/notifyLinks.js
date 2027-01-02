// Đường dẫn trong app cho thông báo (opts.link của notifyUsers/notifyAction/notifyInfo).
// Bấm thông báo đẩy trên điện thoại → app mở đúng màn. Đường dẫn ĐẶT GIỐNG web
// (src/pages/trackingUtils.js targetUrl, common/deepLink.js contractPath) để dùng chung.

const qs = (o) => {
  const s = new URLSearchParams(Object.entries(o).filter(([, v]) => v != null && v !== '')).toString()
  return s ? `?${s}` : ''
}

// Chi tiết HĐ bán, tùy chọn tab (contract-tasks, contract-debt, contract-warranty, ...).
export const contractLink = (contractId, tab, extra = {}) =>
  contractId ? `/qlda/${contractId}${qs({ tab, ...extra })}` : null

// Việc HĐ bán → mở thẳng khung chi tiết việc.
export const contractTaskLink = (contractId, taskId) =>
  contractLink(contractId, 'contract-tasks', { taskId })

// HĐ nhập trong HĐ bán (inTab: info, payment, delivery, customs, guarantee, warranty, progress, serial...).
export const contractInLink = (contractId, inId, inTab) =>
  contractLink(contractId, 'purchase-contract-info', { inId, inTab })

// Việc phòng (module Công việc KT Cơ điện).
export const deptTaskLink = (taskId) => `/cong-viec/kt-co-dien/board${qs({ task: taskId })}`

// Việc của Ban Kỹ thuật (module Công việc kỹ thuật).
export const techTaskLink = (taskId) => `/cong-viec/ky-thuat/board${qs({ task: taskId })}`

// Gói thầu / đầu việc checklist của người được giao (tl=1 mở luôn dòng thời gian).
export const tenderLink = (tenderId, tab) => (tenderId ? `/cong-viec/dau-thau/goi/${tenderId}${qs({ tab })}` : null)
export const tenderItemLink = (itemId, timeline = false) =>
  itemId ? `/viec-dau-thau/${itemId}${timeline ? '?tl=1' : ''}` : null

// Đề xuất: section = inbox (người duyệt) | my (người gửi) | following; req mở thẳng đề xuất.
export const approvalLink = (section, requestId) => `/de-xuat/${section}${qs({ req: requestId })}`
