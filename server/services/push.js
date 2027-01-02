import fs from 'fs'
import crypto from 'crypto'
import { pool } from '../db.js'
import { liveCountsFor } from './liveCounts.js'

// ──────────────────────────────────────────────────────────────────────────────
// Thông báo đẩy (push) tới app mobile qua Firebase Cloud Messaging HTTP v1.
// FCM lo cả Android lẫn iOS (iOS đi qua APNs key gắn vào Firebase project).
//
// Không dùng firebase-admin (nặng): tự ký JWT RS256 bằng service account → đổi lấy
// OAuth access token (cache ~55 phút) → POST messages:send cho từng token thiết bị.
//
// Bật bằng FCM_SERVICE_ACCOUNT_FILE (đường dẫn file JSON service account). Thiếu →
// push TỰ TẮT (no-op), app web và Telegram chạy bình thường. Mọi hàm fire-and-forget,
// tự nuốt lỗi để không ảnh hưởng luồng nghiệp vụ.
// ──────────────────────────────────────────────────────────────────────────────

const OAUTH_URL = 'https://oauth2.googleapis.com/token'
const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging'

let account = null      // { client_email, private_key, project_id } | false (không cấu hình/lỗi)
let accessToken = null  // { value, exp } — exp tính bằng ms

function loadAccount() {
  if (account !== null) return account
  const file = process.env.FCM_SERVICE_ACCOUNT_FILE
  if (!file) { account = false; return account }
  try {
    const json = JSON.parse(fs.readFileSync(file, 'utf8'))
    if (!json.client_email || !json.private_key || !json.project_id) throw new Error('thiếu trường')
    account = json
  } catch (err) {
    console.error('[push] Không đọc được FCM_SERVICE_ACCOUNT_FILE:', err.message)
    account = false
  }
  return account
}

export function pushEnabled() {
  return Boolean(loadAccount())
}

const b64url = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url')

async function getAccessToken() {
  if (accessToken && accessToken.exp - 60_000 > Date.now()) return accessToken.value
  const acc = loadAccount()
  const now = Math.floor(Date.now() / 1000)
  const unsigned = `${b64url({ alg: 'RS256', typ: 'JWT' })}.${b64url({
    iss: acc.client_email, scope: SCOPE, aud: OAUTH_URL, iat: now, exp: now + 3600,
  })}`
  const sig = crypto.createSign('RSA-SHA256').update(unsigned).sign(acc.private_key, 'base64url')
  const res = await fetch(OAUTH_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${sig}`,
    }),
  })
  const data = await res.json().catch(() => null)
  if (!res.ok || !data?.access_token) {
    throw new Error(`OAuth lỗi HTTP ${res.status}: ${data?.error_description || data?.error || ''}`)
  }
  accessToken = { value: data.access_token, exp: Date.now() + (data.expires_in || 3600) * 1000 }
  return accessToken.value
}

// Bóc thẻ HTML (thông điệp Telegram dùng parse_mode=HTML) + giải mã entity cơ bản.
export function stripHtml(s) {
  return String(s ?? '')
    .replace(/<[^>]*>/g, '')
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&amp;/g, '&')
    .trim()
}

// Tách thông điệp thành tiêu đề (dòng đầu) + nội dung (phần còn lại).
function splitTitle(text, fallbackTitle) {
  const lines = stripHtml(text).split('\n').map(l => l.trim()).filter(Boolean)
  if (lines.length <= 1) return { title: fallbackTitle, body: lines[0] || '' }
  return { title: lines[0].slice(0, 120), body: lines.slice(1).join('\n') }
}

// Gửi 1 tin tới 1 token. Trả 'gone' nếu token không còn hiệu lực (cần xóa).
async function sendOne(token, { title, body, link, action, badge }) {
  const acc = loadAccount()
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${acc.project_id}/messages:send`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await getAccessToken()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      message: {
        token,
        notification: { title, body },
        // data chỉ nhận chuỗi; app đọc `link` để mở đúng màn hình khi bấm thông báo.
        // badge = tổng chưa đọc + chờ mình duyệt → số trên icon app (app tự cập nhật lại khi mở).
        data: { link: link || '/', kind: action ? 'action' : 'info', ...(badge != null && { badge: String(badge) }) },
        android: {
          priority: action ? 'HIGH' : 'NORMAL',
          notification: { channel_id: action ? 'action' : 'info', ...(badge != null && { notification_count: badge }) },
        },
        apns: {
          headers: { 'apns-priority': action ? '10' : '5' },
          payload: { aps: { sound: action ? 'default' : undefined, ...(badge != null && { badge }) } },
        },
      },
    }),
  })
  if (res.ok) return 'ok'
  const data = await res.json().catch(() => null)
  const code = data?.error?.details?.find(d => d.errorCode)?.errorCode || data?.error?.status
  if (res.status === 404 || code === 'UNREGISTERED' || code === 'INVALID_ARGUMENT') return 'gone'
  console.error(`[push] FCM lỗi HTTP ${res.status}: ${data?.error?.message || ''}`)
  return 'error'
}

/**
 * Gửi push tới danh sách user (mọi thiết bị đã đăng ký của họ). Fire-and-forget.
 * @param {number[]} userIds
 * @param {string} text  thông điệp (có thể chứa HTML kiểu Telegram, sẽ bị bóc)
 * @param {{ link?: string, action?: boolean, title?: string }} [opts]
 */
export async function pushToUsers(userIds, text, opts = {}) {
  try {
    if (!pushEnabled()) return
    const ids = [...new Set((userIds || []).map(Number).filter(Boolean))]
    if (!ids.length) return
    const { rows } = await pool.query(
      `SELECT d.token, d.user_id, u.role
         FROM device_token d JOIN app_user u ON u.id = d.user_id
        WHERE d.user_id = ANY($1)`, [ids])
    if (!rows.length) return
    const { title, body } = splitTitle(text, opts.title || (opts.action ? 'Cần xử lý' : 'Thông báo'))
    // Số badge theo từng người (chỉ tính cho người có thiết bị). Lỗi đếm → bỏ badge, vẫn gửi.
    const badges = new Map()
    await Promise.all([...new Map(rows.map(r => [r.user_id, r])).values()].map(async (r) => {
      try {
        const c = await liveCountsFor({ id: r.user_id, role: r.role })
        badges.set(r.user_id, c.ct + c.dw + c.tw + c.tn + c.inbox)
      } catch { /* bỏ badge */ }
    }))
    const base = { title, body, link: opts.link, action: Boolean(opts.action) }
    const results = await Promise.allSettled(rows.map(r => sendOne(r.token, { ...base, badge: badges.get(r.user_id) })))
    const gone = rows.filter((_, i) => results[i].value === 'gone').map(r => r.token)
    if (gone.length) await pool.query('DELETE FROM device_token WHERE token = ANY($1)', [gone])
  } catch (err) {
    console.error('[push] pushToUsers:', err.message)
  }
}
