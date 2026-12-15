export const compatiblePresets = Object.freeze({
  OpenRouter: 'https://openrouter.ai/api/v1',
  Groq: 'https://api.groq.com/openai/v1',
  DeepSeek: 'https://api.deepseek.com',
  Mistral: 'https://api.mistral.ai/v1',
  'Together AI': 'https://api.together.xyz/v1',
})

export function compatibleEndpoint(input) {
  try {
    if (typeof input !== 'string' || input.length > 250 || /[?#\\]/.test(input)) return null
    const url = new URL(input.trim())
    const host = url.hostname.toLowerCase().replace(/\.$/, '')
    if (url.protocol !== 'https:' || url.port || url.username || url.password || !host.includes('.') ||
        !/[a-z]/.test(host.split('.').at(-1)) || /(^|\.)(localhost|local|internal|openai\.com|azure\.com|azure\.us|azure\.cn)$/.test(host) ||
        host.startsWith('[')) return null
    const path = url.pathname.replace(/\/+$/, '')
    return url.origin + (path.endsWith('/chat/completions') ? path : path + '/chat/completions')
  } catch { return null }
}
export function compatibleKeyMatches(endpoint, key) {
  if (!endpoint || typeof key !== 'string' || !/^\S{1,400}$/.test(key) ||
      /^sk-(?:proj|svcacct|admin)-/i.test(key) || /^sk-[a-z0-9]{20}T3BlbkFJ[a-z0-9]{20}$/i.test(key) ||
      /^server-(?:gemini|groq)-\d+$/i.test(key)) return false
  const host = new URL(endpoint).hostname.replace(/\.$/, '')
  const vendor = /^sk-or-/i.test(key) ? 'openrouter.ai' : /^gsk_/i.test(key) ? 'api.groq.com'
    : /^(?:AIza|AQ\.)/.test(key) ? 'generativelanguage.googleapis.com' : null
  return !vendor || host === vendor
}
function includesSecret(data, key) {
  if (typeof data === 'string') return data.includes(key)
  if (!data || typeof data !== 'object') return false
  const stack = [data]
  while (stack.length) {
    const next = stack.pop()
    for (const [name, value] of Object.entries(next)) {
      if (name.includes(key) || (typeof value === 'string' && value.includes(key))) return true
      if (value && typeof value === 'object') stack.push(value)
    }
  }
  return false
}
export const compatibleReady = s => s.provider === 'compatible' && s.confirmed &&
  !!compatibleEndpoint(s.compatibleURL) && /^[A-Za-z0-9][A-Za-z0-9._:/-]{0,149}$/.test(s.compatibleModel || '') &&
  compatibleKeyMatches(compatibleEndpoint(s.compatibleURL), s.key)
export async function compatibleRequest(settings, prompt, signal) {
  if (!compatibleReady(settings)) throw Error('Kiểm tra URL, model và xác nhận trước khi dùng key riêng.')
  signal?.throwIfAborted()
  let response
  try {
    response = await fetch(compatibleEndpoint(settings.compatibleURL), {
      method: 'POST', signal, credentials: 'omit', redirect: 'error', cache: 'no-store', referrerPolicy: 'no-referrer',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + settings.key },
      body: JSON.stringify({ model: settings.compatibleModel, messages: [{ role: 'user', content: prompt }] }),
    })
  } catch (error) {
    signal?.throwIfAborted()
    throw Error('Không kết nối được API riêng. Kiểm tra HTTPS, mạng và quyền gọi từ trình duyệt (CORS).')
  }
  signal?.throwIfAborted()
  if (!response.ok) throw Error('API từ chối yêu cầu.', { cause: { status: response.status } })
  const invalid = () => Error('API không trả về nội dung văn bản.')
  let content
  try {
    const data = await response.json()
    content = data?.choices?.[0]?.message?.content
    if (typeof content !== 'string' || !content.trim() || includesSecret(content, settings.key)) throw invalid()
    // Structured text can escape a credential even after the outer JSON was decoded.
    const json = content.match(/\{[\s\S]*\}/)?.[0]
    let decoded
    try { if (json) decoded = JSON.parse(json) } catch { throw invalid() }
    if (includesSecret(decoded, settings.key)) throw invalid()
  } catch {
    signal?.throwIfAborted()
    throw invalid()
  }
  signal?.throwIfAborted()
  return { response: Response.json({ choices: [{ message: { content } }] }), provider: 'OpenAI-compatible', model: settings.compatibleModel }
}
