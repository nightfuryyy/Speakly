import { isSlot } from './provider.js'

// No credentials are used as map keys. Counters live only for this tab.
const cursors = new Map(),
  blocked = new Map(),
  usage = new Map()
export const calls = (model) => usage.get(model) || 0
export function clearPools() {
  cursors.clear()
  blocked.clear()
}

// A settings change may reorder slots. Drop obsolete auth failures, but
// don't let moving/re-entering a key bypass a pending provider cooldown.
// Without retaining credentials we can't identify the old slot after a
// reorder, so temporarily hold its group instead.
export function resetKeyOrder(provider) {
  for (const id of cursors.keys()) if (id.startsWith(provider + '/')) cursors.delete(id)
  for (const [id, state] of blocked) {
    if (!id.startsWith(provider + '/') || !/\/\d+$/.test(id)) continue
    blocked.delete(id)
    const group = id.replace(/\/\d+$/, '')
    if (state.status === 429 && state.until > until(group)) blocked.set(group, state)
  }
}

function retrySeconds(response, info) {
  const raw = response.headers.get('retry-after')
  const header = raw && Number.isFinite(+raw) ? +raw : (Date.parse(raw) - Date.now()) / 1000
  const details = Array.isArray(info?.error?.details) ? info.error.details : []
  const delay = details.find((d) => typeof d?.retryDelay === 'string')?.retryDelay
  const value = parseFloat(
    delay || info?.error?.message?.match?.(/(?:retry in|try again in)\s+([\d.]+)s/i)?.[1],
  )
  // Never shorten a provider cooldown when both Retry-After and RetryInfo are present.
  const seconds = [header, value].filter((n) => Number.isFinite(n) && n >= 0)
  return seconds.length ? Math.max(1, Math.ceil(Math.max(...seconds))) : 60
}

// Shared by the client and private relay. Never forward the provider's quota
// dimensions, project identifiers or error message to a browser using slots.
export function geminiQuotaScope(info, model) {
  const error = info?.error
  const details = Array.isArray(error?.details) ? error.details : []
  const violations = details.flatMap((v) => (Array.isArray(v?.violations) ? v.violations : []))
  const codes = [
    error?.message,
    error?.reason,
    ...details.map((d) => d?.reason),
    ...violations.map((v) => v?.quotaId),
  ]
  if (
    codes.some(
      (value) =>
        typeof value === 'string' &&
        /^Rate limit$|billing.?(account|disabled)|spend.(based|limit)|per.?account|account.wide/i.test(
          value,
        ),
    )
  )
    return 'global'
  if (violations.length && violations.every((v) => v?.quotaDimensions?.model === model)) return 'model'
  return 'project'
}

function generationScope(data, model, key) {
  const scope = data?.error?.quotaScope
  if (isSlot(key) && ['model', 'global', 'project'].includes(scope)) return scope
  return geminiQuotaScope(data, model)
}

function pause(signal) {
  signal?.throwIfAborted()
  return new Promise((resolve, reject) => {
    const timer = setTimeout(
      () => {
        signal?.removeEventListener('abort', cancel)
        resolve()
      },
      800 + Math.random() * 400,
    )
    function cancel() {
      clearTimeout(timer)
      reject(signal.reason)
    }
    signal?.addEventListener('abort', cancel, { once: true })
  })
}

const until = (id) => blocked.get(id)?.until || 0
function block(id, delay, scope, status) {
  const deadline = Date.now() + delay * 1000
  if (deadline > until(id)) blocked.set(id, { until: deadline, scope, status })
}

export async function pooled(settings, provider, model, send, signal, options = {}) {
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
  // All generateContent callers (including probes and YouTube) must both
  // read and write the same group. Speech/Live use different APIs.
  const generation = gem && (options.generation || options.coaching)
  const group = generation ? 'Gemini/generation' : id
  function cooldown(i) {
    const ids = [provider, group, group + '/' + i, id, id + '/' + i]
    if (isSlot(keys[i])) ids.push('relay')
    return ids.map((bucket) => blocked.get(bucket)).filter(Boolean)
      .sort((a, b) => b.until - a.until)[0]
  }
  const tried = new Set()
  let lastError
  for (let attempt = 0; attempt < Math.min(2, keys.length, options.limit ?? 2); attempt++) {
    if (options.coaching && (attempt || options.keyIndex != null)) await pause(signal)
    signal?.throwIfAborted()
    const start = (cursors.get(id) || 0) % keys.length
    const readyAt = (i) => cooldown(i)?.until || 0
    const order =
      options.keyIndex == null ? keys.map((_, i) => (i + start) % keys.length) : [options.keyIndex]
    const i = order.find((i) => !tried.has(i) && readyAt(i) <= Date.now())
    if (i == null) {
      if (lastError) throw lastError
      const next = order.map(cooldown).sort((a, b) => a.until - b.until)[0]
      const seconds = Math.max(1, Math.ceil((next.until - Date.now()) / 1000))
      throw Error('Hãy chờ thêm ' + seconds + ' giây theo yêu cầu của ' + provider + '.', {
        cause: { scope: next.scope, status: next.status },
      })
    }
    tried.add(i)
    cursors.set(id, (i + 1) % keys.length)
    usage.set(model, calls(model) + 1)
    const res = await send(keys[i], i)
    signal?.throwIfAborted()
    if (res.ok) return res
    const outage = options.coaching && res.status === 503
    if (!outage && ![400, 401, 403, 429].includes(res.status)) return res
    const data = await res
      .clone()
      .json()
      .catch(() => null)
    signal?.throwIfAborted()
    if (res.status === 403 && options.stopRotation?.(data)) return res
    if (res.status === 429 || outage) {
      const delay = retrySeconds(res, data)
      // A throttle at our shared relay applies to *both* providers. It
      // must not trigger retries through another slot or a Groq request.
      const relay = isSlot(keys[i]) && data?.error?.message === 'Rate limit'
      const scope = relay ? 'relay' : outage ? 'model'
        : generation ? generationScope(data, model, keys[i]) : undefined
      const rotate = !outage && independent === true && !['global', 'relay'].includes(scope) && keys.length > 1
      const bucket = relay ? 'relay' : scope === 'global' ? provider : scope === 'model' ? id : group
      block(rotate ? bucket + '/' + i : bucket, delay, scope, res.status)
      lastError = Error(
        outage
          ? provider + ' đang bận (503). Thử lại sau ' + delay + ' giây.'
          : 'Đã chạm giới hạn ' +
              provider +
              '. Thử lại sau ' +
              delay +
              ' giây. Hạn mức ngày có thể cần chờ lâu hơn.',
        { cause: { status: res.status, scope, info: options.coaching ? undefined : data } },
      )
      if (!rotate) throw lastError
    } else if (
      res.status === 401 ||
      (!options.coaching && res.status === 403) ||
      /API_KEY_INVALID|API key not valid/i.test(JSON.stringify(data))
    ) {
      block(id + '/' + i, 60)
      lastError = Error(
        provider +
          ' chưa cấp quyền cho key số ' +
          (i + 1) +
          '. Kiểm tra key, khu vực và quyền dùng model.',
        { cause: { status: res.status, info: options.coaching ? undefined : data } },
      )
    } else return res
  }
  throw lastError
}
