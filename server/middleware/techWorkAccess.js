import { pool } from '../db.js'
import { HEAD_POSITION_IDS } from '../auth/positionIds.js'
import { DEPT_KY_THUAT } from '../auth/departmentIds.js'
import { upperRole } from '../services/techWorkTree.js'

// ─────────────────────────────────────────────────────────────────────────────
// Phân quyền cho module Quản lý công việc — Ban Kỹ thuật (department id 8).
// Mẫu giống contractAccess.js: admin (role=1) toàn quyền; còn lại kiểm tra DB.
//
// Phạm vi RBAC của module này CHỈ là "ai được VÀO module" (quyền module.techwork.view, cấp
// theo vị trí/phòng ban). Bên trong: phải là thành viên phòng (department_id = 8), và nhân viên
// chỉ đọc được việc CỦA MÌNH (canViewTask/ownTaskSql) — Trưởng/Phó ban + admin đọc cả ban;
// quyền quản lý (tạo/giao/sửa/xóa) neo theo CHỨC DANH Trưởng ban / Phó ban (position id 3,4).
// Toàn bộ phần "bên trong" này HARDCODE — không qua RBAC.
// ─────────────────────────────────────────────────────────────────────────────

// Module này là bản sao ĐỘC LẬP của module ban Dự án & CGCN (deptWork*): bảng tech_work_*, API
// /tech-work, quyền module.techwork.view. Sửa bên này không ảnh hưởng bên kia và ngược lại.
// ID phòng lấy từ nguồn chung auth/departmentIds.js.
export const TECH_WORK_DEPT_ID = DEPT_KY_THUAT

// Chức danh được coi là quản lý phòng việc: Trưởng ban / Phó ban — cùng nguồn
// HEAD_POSITION_IDS (auth/positionIds.js) với kế thừa TP/PP trong permissions.js.
export const MANAGER_POSITION_IDS = HEAD_POSITION_IDS

const ID_RE = /^\d+$/

function paramId(req, name) {
  const v = String(req.params?.[name] ?? '').trim()
  return ID_RE.test(v) ? v : null
}

const isAdmin = (req) => Number(req.user?.role) === 1

// Thành viên phòng = nhân sự thuộc Ban Kỹ thuật (app_user.department_id = 8).
async function queryIsMember(userId) {
  const { rows } = await pool.query(
    `SELECT 1 FROM app_user WHERE id = $1 AND department_id = $2 LIMIT 1`,
    [userId, TECH_WORK_DEPT_ID],
  )
  return rows.length > 0
}

// Quản lý phòng = nhân sự thuộc Ban Kỹ thuật VÀ giữ chức danh Trưởng/Phó ban.
async function queryIsHeadOrDeputy(userId) {
  const { rows } = await pool.query(
    `SELECT 1
       FROM app_user u
       JOIN app_user_position ap ON ap.user_id = u.id
      WHERE u.id = $1 AND u.department_id = $2
        AND ap.position_id = ANY($3::int[]) LIMIT 1`,
    [userId, TECH_WORK_DEPT_ID, MANAGER_POSITION_IDS],
  )
  return rows.length > 0
}

// Cho controller dùng để áp luật nghiệp vụ (vd: NV chỉ tạo việc khách hàng tự nhận).
// admin (role=1) coi như head. userRole là app_user.role (chuỗi).
export async function userIsHeadOrDeputy(userId, userRole) {
  if (Number(userRole) === 1) return true
  return queryIsHeadOrDeputy(userId)
}

const FORBIDDEN = (res, msg) => res.status(403).json({ error: msg })

// Đã đăng nhập + là thành viên Ban Kỹ thuật. Gác đọc bảng/việc + ghi nhật ký.
export async function isDeptMember(req, res, next) {
  try {
    if (isAdmin(req)) return next()
    if (await queryIsMember(req.user.id)) return next()
    FORBIDDEN(res, 'Chỉ thành viên Ban Kỹ thuật mới được truy cập mục này.')
  } catch (err) { next(err) }
}

// Trưởng/phó phòng. Gác tạo/giao/sửa/xóa việc + quản lý team/thành viên.
export async function isHeadOrDeputy(req, res, next) {
  try {
    if (isAdmin(req)) return next()
    if (await queryIsHeadOrDeputy(req.user.id)) return next()
    FORBIDDEN(res, 'Chỉ trưởng/phó phòng (hoặc admin) mới được thực hiện thao tác này.')
  } catch (err) { next(err) }
}

// ── Phạm vi XEM việc ─────────────────────────────────────────────────────────
// Trưởng/Phó ban + admin: xem việc của cả ban. Nhân viên: chỉ việc mình đang được giao
// (is_active — gồm cả lượt chuyển đến đang chờ nhận) hoặc việc mình tạo, KÈM mọi việc con/cháu
// bên dưới (không ngược lại: người làm việc con không xem được việc cha).
// Điều kiện SQL cho nhân viên, dùng với bảng tech_work_task bí danh `t`; ph = '$n' của user id.
// Việc cấp trên dò tối đa 2 bậc vì cây chỉ có 3 cấp (MAX_LEVEL trong services/techWorkTree.js).
export const ownTaskSql = (ph) => `EXISTS (
  SELECT 1 FROM tech_work_task vt
   WHERE vt.id IN (t.id, t.parent_id, (SELECT vp.parent_id FROM tech_work_task vp WHERE vp.id = t.parent_id))
     AND (vt.created_by = ${ph} OR EXISTS (
       SELECT 1 FROM tech_work_assignment va
        WHERE va.task_id = vt.id AND va.assignee_id = ${ph} AND va.is_active)))`

// true/false = được/không được xem; null = việc không tồn tại.
export async function userCanViewTask(user, taskId) {
  const { rows } = await pool.query(
    `SELECT ${ownTaskSql('$2')} AS own FROM tech_work_task t WHERE t.id = $1`,
    [taskId, user.id],
  )
  if (!rows.length) return null
  if (await userIsHeadOrDeputy(user.id, user.role)) return true
  return rows[0].own && await queryIsMember(user.id)
}

// Gác mọi API đọc/ghi nội dung của MỘT việc.
export function canViewTask(param = 'id') {
  return async (req, res, next) => {
    try {
      const taskId = paramId(req, param)
      if (!taskId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      const ok = await userCanViewTask(req.user, taskId)
      if (ok === null) return res.status(404).json({ error: 'Không tìm thấy công việc.' })
      if (ok) return next()
      FORBIDDEN(res, 'Bạn chỉ xem được công việc được giao cho mình hoặc do mình tạo.')
    } catch (err) { next(err) }
  }
}

// Đổi TRẠNG THÁI việc: người ĐANG ĐƯỢC GIAO (mọi người trong nhóm, không chỉ nhóm
// trưởng), NGƯỜI GIAO việc, nhóm trưởng việc cấp trên, trưởng/phó phòng hoặc admin. Người được giao chỉ tự báo
// "Hoàn thành" → việc vào diện CHỜ XÁC NHẬN (techWorkStatusController áp luật đó).
export function isTaskLeadOrHead(param = 'id') {
  return async (req, res, next) => {
    try {
      if (isAdmin(req)) return next()
      const taskId = paramId(req, param)
      if (!taskId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      if (await queryIsHeadOrDeputy(req.user.id)) return next()
      const { rows } = await pool.query(
        `SELECT 1
           FROM tech_work_task t
          WHERE t.id = $1
            AND ( t.created_by = $2
                  OR EXISTS (SELECT 1 FROM tech_work_assignment a
                              WHERE a.task_id = t.id AND a.assignee_id = $2 AND a.is_active) )
          LIMIT 1`,
        [taskId, req.user.id],
      )
      if (rows.length || (await upperRole(taskId, req.user.id)).lead) return next()
      FORBIDDEN(res, 'Chỉ người được giao, người giao việc, nhóm trưởng việc cha hoặc trưởng/phó phòng mới được đổi trạng thái.')
    } catch (err) { next(err) }
  }
}

// Người đang được giao việc (assignment active). Gác chuyển việc/đẩy cấp trên/báo vấn đề/upload.
export function isAssigneeOf(param = 'id') {
  return async (req, res, next) => {
    try {
      if (isAdmin(req)) return next()
      const taskId = paramId(req, param)
      if (!taskId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      const { rows } = await pool.query(
        `SELECT 1 FROM tech_work_assignment
          WHERE task_id = $1 AND assignee_id = $2 AND is_active LIMIT 1`,
        [taskId, req.user.id],
      )
      if (rows.length) return next()
      FORBIDDEN(res, 'Chỉ người đang được giao việc mới được thực hiện thao tác này.')
    } catch (err) { next(err) }
  }
}

// Trưởng/phó phòng, người đang được giao HOẶC người tạo việc (người tạo việc con giao cho người
// khác vẫn phải đính kèm được tệp lúc tạo). Gác upload đính kèm cho việc.
export function isHeadDeputyOrAssignee(param = 'id') {
  return async (req, res, next) => {
    try {
      if (isAdmin(req)) return next()
      const taskId = paramId(req, param)
      if (!taskId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      if (await queryIsHeadOrDeputy(req.user.id)) return next()
      const { rows } = await pool.query(
        `SELECT 1 FROM tech_work_assignment
          WHERE task_id = $1 AND assignee_id = $2 AND is_active
         UNION ALL
         SELECT 1 FROM tech_work_task WHERE id = $1 AND created_by = $2 LIMIT 1`,
        [taskId, req.user.id],
      )
      if (rows.length) return next()
      FORBIDDEN(res, 'Chỉ trưởng/phó phòng, người giao hoặc người được giao việc mới được thực hiện thao tác này.')
    } catch (err) { next(err) }
  }
}

// Người đang giữ một assignment (active + đã nhận). Gác khởi tạo chuyển việc trên assignment đó.
export function isAssignmentHolder(param = 'id') {
  return async (req, res, next) => {
    try {
      if (isAdmin(req)) return next()
      const assignmentId = paramId(req, param)
      if (!assignmentId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      const { rows } = await pool.query(
        `SELECT 1 FROM tech_work_assignment
          WHERE id = $1 AND assignee_id = $2 AND is_active AND accept_state = 'accepted' LIMIT 1`,
        [assignmentId, req.user.id],
      )
      if (rows.length) return next()
      FORBIDDEN(res, 'Chỉ người đang giữ việc mới được chuyển việc.')
    } catch (err) { next(err) }
  }
}

// Người nhận của một lượt chuyển việc đang chờ (assignment.accept_state='pending'). Gác accept/reject.
export function isHandoffRecipient(param = 'id') {
  return async (req, res, next) => {
    try {
      if (isAdmin(req)) return next()
      const assignmentId = paramId(req, param)
      if (!assignmentId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      const { rows } = await pool.query(
        `SELECT 1 FROM tech_work_assignment
          WHERE id = $1 AND assignee_id = $2 AND accept_state = 'pending' LIMIT 1`,
        [assignmentId, req.user.id],
      )
      if (rows.length) return next()
      FORBIDDEN(res, 'Chỉ người được chuyển việc mới được chấp nhận/từ chối.')
    } catch (err) { next(err) }
  }
}

// Chủ của dòng nhật ký. Gác sửa/xóa nhật ký của chính mình.
export function isLogOwner(param = 'id') {
  return async (req, res, next) => {
    try {
      if (isAdmin(req)) return next()
      const logId = paramId(req, param)
      if (!logId) return res.status(400).json({ error: 'Tham số id không hợp lệ.' })
      const { rows } = await pool.query(
        'SELECT 1 FROM tech_work_log WHERE id = $1 AND user_id = $2 LIMIT 1',
        [logId, req.user.id],
      )
      if (rows.length) return next()
      FORBIDDEN(res, 'Bạn chỉ được sửa/xóa nhật ký của chính mình.')
    } catch (err) { next(err) }
  }
}
