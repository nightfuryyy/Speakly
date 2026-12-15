import { checkedFetch, reportError } from './clientErrors.js'
import { providerOperation } from './errorCodes.js'
import { readKeys } from './env.js'
// A private server identifies credentials with non-secret slot numbers.
// Only explicitly supplied client credentials go directly to the providers.
export const isSlot = (value) => /^server-(gemini|groq)-[1-9]\d*$/.test(value)
let configuredGemini=[]
export const managedGeminiKeys = () => configuredGemini
export async function providerFetch(url, opts, model) {
  const key = opts.headers['x-goog-api-key'] || opts.headers.Authorization?.replace(/^Bearer /, '')
  const operation = providerOperation(String(url), model)
  if (!isSlot(key)) {
    if (configuredGemini.length && String(url).startsWith('https://generativelanguage.googleapis.com/'))
      throw Error('Speakly đang dùng Gemini qua Render. Chọn key máy chủ trong Cài đặt AI.')
    return checkedFetch(url, opts, operation, 'direct')
  }
  return checkedFetch('/__speakly/provider', {
    method: 'POST',
    credentials: 'same-origin',
    redirect: 'error',
    cache: 'no-store',
    signal: opts.signal,
    headers: { 'Content-Type': 'application/json', 'x-speakly': 'personal' },
    body: JSON.stringify({
      url: String(url),
      slot: key,
      data: opts.body ? JSON.parse(opts.body) : null,
    }),
  }, operation, 'relay')
}
export async function defaults(signal) {
  const local = location.origin === 'http://127.0.0.1:4174'
  if (
    !local &&
    !location.hostname.endsWith('.chatgpt.site') &&
    location.origin !== 'http://127.0.0.1:4184'
  )
    return
  const response = await checkedFetch(local ? '/__speakly/keys' : '/__speakly/config', {
    method: 'POST',
    headers: { 'x-speakly': local ? 'local' : 'personal' },
    signal,
    credentials: 'same-origin',
    cache: 'no-store',
    redirect: 'error',
  }, 'config', 'relay')
  if (!response.ok) return
  if (local) {
    return readKeys(await response.text())
  }
  const data = await response.json().catch(error => {
    if (!signal?.aborted) reportError('decode', 'config', 'relay')
    throw error
  })
  const slots = (name) =>
    Array.from(
      { length: Math.min(100, data[name] || 0) },
      (_, idx) => 'server-' + name + '-' + (idx + 1),
    )
  const gemini = slots('gemini')
  configuredGemini = data.geminiRender === true ? gemini : []
  return { gemini, groq: slots('groq'), orpheus: data.orpheus, managedSignIn: data.managedSignIn === true, geminiRender: data.geminiRender === true }
}
