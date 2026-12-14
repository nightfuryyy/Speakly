// No credentials are used as map keys. Counters live only for this tab.
const cursors = new Map(),
  blocked = new Map(),
  usage = new Map()
export const calls = (model) => usage.get(model) || 0
export function clearPools() {
  cursors.clear()
  blocked.clear()
}

function retrySeconds(response, info) {
  const raw = response.headers.get('retry-after')
  if (raw && Number.isFinite(+raw)) return Math.ceil(+raw)
  if (raw && Number.isFinite(Date.parse(raw))) return Math.ceil((Date.parse(raw) - Date.now()) / 1000)
  const details = Array.isArray(info?.error?.details) ? info.error.details : []
  const delay = details.find((d) => typeof d?.retryDelay === 'string')?.retryDelay
  const value = parseFloat(
    delay || info?.error?.message?.match(/(?:retry in|try again in)\s+([\d.]+)s/i)?.[1],
  )
  return Number.isFinite(value) && value > 0 ? Math.ceil(value) : 60
}
export async function pooled(settings, provider, model, send, signal) {
  const gem = provider === 'Gemini'
  const keys = [
    ...new Set((gem ? [settings.key, ...(settings.spares || [])] : settings.groq || []).filter(Boolean)),
  ]
  if (
    !keys.length ||
    (gem ? settings.provider !== 'gemini' || !settings.confirmed : !settings.groqConfirmed)
  )
    throw Error('Hãy thêm key và xác nhận gói miễn phí của ' + provider + ' trong Cài đặt AI.')
  const independent = gem ? settings.geminiSeparate : settings.groqSeparate
  const id = provider + '/' + model
  const tried = new Set()
  let lastError
  for (let attempt = 0; attempt < Math.min(2, keys.length); attempt++) {
    signal?.throwIfAborted()
    const start = (cursors.get(id) || 0) % keys.length
    const until = (i) => Math.max(blocked.get(id) || 0, blocked.get(id + '/' + i) || 0)
    const order = keys.map((_, i) => (i + start) % keys.length)
    const i = order.find((i) => !tried.has(i) && until(i) <= Date.now())
    if (i == null) {
      const seconds = Math.ceil((Math.min(...order.map(until)) - Date.now()) / 1000)
      throw lastError || Error('Hãy chờ thêm ' + seconds + ' giây theo yêu cầu của ' + provider + '.')
    }
    tried.add(i)
    cursors.set(id, (i + 1) % keys.length)
    usage.set(model, calls(model) + 1)
    const res = await send(keys[i])
    if (res.ok) return res
    if (![400, 401, 403, 429].includes(res.status)) return res
    const data = await res
      .clone()
      .json()
      .catch(() => null)
    if (res.status === 429) {
      const delay = Math.max(1, retrySeconds(res, data))
      blocked.set(independent ? id + '/' + i : id, Date.now() + delay * 1000)
      lastError = Error(
        'Đã chạm giới hạn ' +
          provider +
          '. Thử lại sau ' +
          delay +
          ' giây. Hạn mức ngày có thể cần chờ lâu hơn.',
        { cause: { status: res.status, info: data } },
      )
      if (!independent) throw lastError
    } else if (
      res.status === 401 ||
      res.status === 403 ||
      /API_KEY_INVALID|API key not valid/i.test(JSON.stringify(data))
    ) {
      blocked.set(id + '/' + i, Date.now() + 60000)
      lastError = Error(
        provider +
          ' chưa cấp quyền cho key số ' +
          (i + 1) +
          '. Kiểm tra key, khu vực và quyền dùng model.',
        { cause: { status: res.status, info: data } },
      )
    } else return res
  }
  throw lastError
}
