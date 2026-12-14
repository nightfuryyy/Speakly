// Only server-side TiDB Cloud HTTP credentials, never browser data or a root DSN.
const maxUpstream = 1024 * 1024

export function configuration(value) {
  if (!value || /[\s\\?#]/.test(value)) return null
  try {
    const url = new URL(value)
    const user = decodeURIComponent(url.username)
    if (url.protocol !== 'mysql:' || !/^([a-z0-9-]+\.)+tidbcloud\.com$/i.test(url.hostname) ||
        !/^[a-z0-9_-]+(?:\.[a-z0-9_-]+)*$/i.test(user) || /(^|\.)root$/i.test(user) || !url.password ||
        (url.port && url.port !== '4000') || /[\x00-\x1f\x7f]/.test(decodeURIComponent(url.password)) ||
        !/^\/[a-zA-Z0-9_]{1,64}$/.test(url.pathname) ||
        /^\/(mysql|sys|information_schema|performance_schema|metrics_schema|test)$/i.test(url.pathname)) return null
    return { url: value, catalog: [url.hostname, url.pathname, user].join(':'),
      host: url.hostname.toLowerCase(), database: url.pathname.toLowerCase(), user: user.toLowerCase() }
  } catch {
    return null
  }
}

// Limit the decompressed response too: a row count alone does not bound JSON.
export async function boundedFetch(input, init, signal) {
  const response = await fetch(input, { ...init, redirect: 'manual', signal })
  if (!response.ok || !response.body) throw Error('Upstream unavailable')
  const chunks = []
  let length = 0
  const reader = response.body.getReader()
  while (true) {
    const { value, done } = await reader.read()
    if (done) break
    length += value.byteLength
    if (length > maxUpstream) {
      await reader.cancel()
      throw Error('Upstream too large')
    }
    chunks.push(value)
  }
  return new Response(new Blob(chunks), { headers: response.headers })
}
