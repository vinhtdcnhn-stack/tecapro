// Kiểm tra trường nhập của việc phòng: ngày bắt đầu + mã đầu việc.
// Quy ước: undefined (client không gửi, vd app cũ) → value undefined để nơi gọi giữ giá trị cũ.

const vnFmt = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })

// Ngày 'yyyy-mm-dd' theo giờ VN của một mốc thời gian (mặc định: bây giờ).
export const vnDay = (ts) => vnFmt.format(new Date(ts))
export const vnToday = () => vnFmt.format(new Date())

export function parseStartDate(raw) {
  if (raw === undefined) return { value: undefined }
  const s = String(raw ?? '').slice(0, 10)
  if (!s) return { error: 'Ngày bắt đầu không được để trống.' }
  const d = /^\d{4}-\d{2}-\d{2}$/.test(s) ? new Date(`${s}T00:00:00Z`) : null
  if (!d || Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s) {
    return { error: 'Ngày bắt đầu không hợp lệ.' }
  }
  return { value: s }
}

export const TASK_CODE_MAX = 100
export function parseTaskCode(raw) {
  if (raw === undefined) return { value: undefined }
  const s = String(raw ?? '').trim()
  if (s.length > TASK_CODE_MAX) return { error: `Mã đầu việc tối đa ${TASK_CODE_MAX} ký tự.` }
  return { value: s || null }
}

export function dateOrderError(startDate, dueDate) {
  return startDate && dueDate && startDate > String(dueDate).slice(0, 10)
    ? 'Ngày bắt đầu không được sau thời hạn hoàn thành.' : null
}
