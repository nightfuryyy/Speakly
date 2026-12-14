import { readKeys } from './env.js'
// A private server identifies credentials with non-secret slot numbers.
// Only explicitly supplied client credentials go directly to the providers.
export const isSlot = (value) => /^server-(gemini|groq)-[1-9]\d*$/.test(value)
export async function providerFetch(url, opts) {
  const key = opts.headers['x-goog-api-key'] || opts.headers.Authorization?.replace(/^Bearer /, '')
  if (!isSlot(key)) return fetch(url, opts)
  return fetch('/__speakly/provider', {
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
  })
}
export async function defaults(signal) {
  const local = location.origin === 'http://127.0.0.1:4174'
  if (
    !local &&
    !location.hostname.endsWith('.chatgpt.site') &&
    location.origin !== 'http://127.0.0.1:4184'
  )
    return
  const response = await fetch(local ? '/__speakly/keys' : '/__speakly/config', {
    method: 'POST',
    headers: { 'x-speakly': local ? 'local' : 'personal' },
    signal,
    credentials: 'same-origin',
    cache: 'no-store',
    redirect: 'error',
  })
  if (!response.ok) return
  if (local) {
    return readKeys(await response.text())
  }
  const data = await response.json()
  const slots = (name) =>
    Array.from(
      { length: Math.min(100, data[name] || 0) },
      (_, idx) => 'server-' + name + '-' + (idx + 1),
    )
  return { gemini: slots('gemini'), groq: slots('groq'), orpheus: data.orpheus }
}
