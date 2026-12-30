import { Router } from 'express'
import {
  isDeptMember, canViewTask, isHeadOrDeputy, isTaskLeadOrHead, isHeadDeputyOrAssignee,
  isAssigneeOf, isAssignmentHolder, isHandoffRecipient, isLogOwner,
} from '../middleware/deptWorkAccess.js'
import {
  getTeams, getMembers,
} from '../controllers/deptWorkTeamController.js'
import {
  getTasks, getTask, createTask, updateTask, deleteTask,
} from '../controllers/deptWorkTaskController.js'
import {
  updateTaskStatus, confirmCompletion, rejectCompletion,
} from '../controllers/deptWorkStatusController.js'
import {
  upload, getAttachments, uploadAttachment, deleteAttachment,
} from '../controllers/deptWorkTaskAttachmentController.js'
import {
  handoff, acceptHandoff, rejectHandoff, escalate, escalateResolve,
} from '../controllers/deptWorkTransferController.js'
import {
  getEntries, addEntry, deleteEntry, getUnreadCount, addEntryImage, uploadEntryImage,
} from '../controllers/deptWorkEntryController.js'
import {
  getLogs, addLog, updateLog, deleteLog, getCapacity,
} from '../controllers/deptWorkLogController.js'
import { getStats } from '../controllers/deptWorkStatsController.js'
import { getReportEntries } from '../controllers/deptWorkReportController.js'

// Tất cả route đã nằm sau requireAuth (mount trong routes/index.js).
// Tiền tố /dept-work. Đọc cần là thành viên phòng; ghi cấu hình cần trưởng/phó phòng.
const router = Router()

// Team + danh sách thành viên (đọc; thành viên/quyền suy từ phòng + chức danh)
router.get('/dept-work/teams', isDeptMember, getTeams)
router.get('/dept-work/members', isDeptMember, getMembers)

// Việc: nhân viên chỉ đọc việc của mình (getTasks tự lọc, còn lại gác bằng canViewTask), quản lý
// đọc cả ban; tạo cho mọi thành viên (controller áp luật NV/head);
// sửa/xóa chỉ head/deputy; đổi trạng thái chỉ nhóm trưởng/head.
router.get('/dept-work/tasks', isDeptMember, getTasks)
router.get('/dept-work/tasks/:id', canViewTask('id'), getTask)
router.post('/dept-work/tasks', isDeptMember, createTask)
router.put('/dept-work/tasks/:id', isHeadOrDeputy, updateTask)
router.put('/dept-work/tasks/:id/status', isTaskLeadOrHead('id'), updateTaskStatus)
// Xác nhận / trả lại kết quả: người giao việc + trưởng/phó phòng + admin (gác trong controller).
router.post('/dept-work/tasks/:id/completion/confirm', isDeptMember, confirmCompletion)
router.post('/dept-work/tasks/:id/completion/reject',  isDeptMember, rejectCompletion)
router.delete('/dept-work/tasks/:id', isHeadOrDeputy, deleteTask)

// Đính kèm tệp cho việc (guard ĐẶT TRƯỚC multer để request không có quyền không ghi file ra đĩa).
router.get('/dept-work/tasks/:taskId/attachments', canViewTask('taskId'), getAttachments)
router.post('/dept-work/tasks/:taskId/attachments', isHeadDeputyOrAssignee('taskId'), upload.single('file'), uploadAttachment)
router.delete('/dept-work/task-attachments/:id', isDeptMember, deleteAttachment)

// Chuyển việc ngang (cần chấp nhận) + đẩy việc lên cấp trên (escalation).
router.post('/dept-work/assignments/:id/handoff', isAssignmentHolder('id'), handoff)
router.post('/dept-work/assignments/:id/accept', isHandoffRecipient('id'), acceptHandoff)
router.post('/dept-work/assignments/:id/reject', isHandoffRecipient('id'), rejectHandoff)
router.post('/dept-work/tasks/:id/escalate', isAssigneeOf('id'), escalate)
router.post('/dept-work/tasks/:id/escalate-resolve', isHeadOrDeputy, escalateResolve)

// Tổng số mục chưa đọc của người dùng (cho cảnh báo nền đỏ toàn trang).
router.get('/dept-work/unread-count', isDeptMember, getUnreadCount)

// Dòng thời gian trao đổi của việc (báo cáo/chỉ đạo/quyết định/trao đổi):
// đọc/đăng cần xem được việc (đọc tự ghi mốc đã đọc); thêm/xóa gác theo vai trò trong controller.
router.get('/dept-work/tasks/:taskId/entries', canViewTask('taskId'), getEntries)
router.post('/dept-work/tasks/:taskId/entries', canViewTask('taskId'), addEntry)
router.delete('/dept-work/entries/:id', isDeptMember, deleteEntry)
// Đính ảnh cho một mục dòng thời gian (quyền gác trong controller theo tác giả/trưởng-phó).
router.post('/dept-work/entries/:id/images', isDeptMember, uploadEntryImage.single('image'), addEntryImage)

// Nhật ký công việc + báo cáo năng lực. Ghi cho chính mình; sửa/xóa chỉ chủ nhật ký.
router.get('/dept-work/logs', isDeptMember, getLogs)
router.post('/dept-work/logs', isDeptMember, addLog)
router.put('/dept-work/logs/:id', isLogOwner('id'), updateLog)
router.delete('/dept-work/logs/:id', isLogOwner('id'), deleteLog)
router.get('/dept-work/capacity', isDeptMember, getCapacity)
// Thống kê số việc theo năm (cả ban + từng người) — chỉ quản lý.
router.get('/dept-work/stats', isHeadOrDeputy, getStats)
// Nội dung báo cáo đăng trong kỳ (trang Báo cáo) — nhân viên chỉ nhận của việc mình xem được.
router.get('/dept-work/report-entries', isDeptMember, getReportEntries)

export default router
