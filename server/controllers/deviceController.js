import { pool } from '../db.js'

// ==================== THIẾT BỊ MOBILE (push token) ====================
// App Flutter gọi sau khi đăng nhập / khi FCM cấp token mới, và gọi xóa khi đăng xuất.
// Danh tính luôn lấy từ req.user — không nhận userId từ client.

const PLATFORMS = new Set(['android', 'ios'])

// POST /api/devices  { token, platform, app_version?, device_name? }
// UPSERT theo token: máy chuyển sang người dùng khác thì gán lại cho người mới.
export async function registerDevice(req, res) {
  const token = String(req.body?.token ?? '').trim()
  const platform = String(req.body?.platform ?? '').trim().toLowerCase()
  if (!token || token.length > 4096) {
    res.status(400).json({ error: 'Thiếu token thiết bị.' })
    return
  }
  if (!PLATFORMS.has(platform)) {
    res.status(400).json({ error: 'platform phải là android hoặc ios.' })
    return
  }
  const appVersion = req.body?.app_version ? String(req.body.app_version).slice(0, 32) : null
  const deviceName = req.body?.device_name ? String(req.body.device_name).slice(0, 128) : null
  await pool.query(
    `INSERT INTO device_token (user_id, token, platform, app_version, device_name)
     VALUES ($1, $2, $3, $4, $5)
     ON CONFLICT (token) DO UPDATE
       SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform,
           app_version = EXCLUDED.app_version, device_name = EXCLUDED.device_name,
           last_seen_at = now()`,
    [req.user.id, token, platform, appVersion, deviceName],
  )
  res.json({ success: true })
}

// DELETE /api/devices  { token } — chỉ xóa được token của chính mình.
export async function unregisterDevice(req, res) {
  const token = String(req.body?.token ?? '').trim()
  if (!token) {
    res.status(400).json({ error: 'Thiếu token thiết bị.' })
    return
  }
  await pool.query('DELETE FROM device_token WHERE token = $1 AND user_id = $2', [token, req.user.id])
  res.json({ success: true })
}
