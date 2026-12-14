import { providerFetch } from './provider.js'
import { pooled } from './quota.js'
export { calls } from './quota.js'
export const hydrogen = 'gemini-4-hydrogen'
// Manually reviewed Free Tier offerings. Listing a model is NOT proof of free quota.
// Keep the allowlist closed even if models.list returns additional models.
export const models = [
  'gemini-3.5-flash-lite',
  'gemini-3.6-flash',
  'gemini-3.8-flash',
  'gemini-3.1-flash-lite',
  hydrogen,
]
const base = 'https://generativelanguage.googleapis.com/v1beta/models'
function check(settings) {
  if (
    settings.provider !== 'gemini' ||
    !settings.key?.trim() ||
    !models.includes(settings.model) ||
    !settings.confirmed
  )
    throw Error('Vui lòng kiểm tra key và xác nhận dự án Gemini Free Tier trong Cài đặt AI.')
}
export async function compatibleModels(settings, signal) {
  check(settings)
  const available = new Set()
  let token
  do {
    const url = new URL(base)
    url.searchParams.set('pageSize', '1000')
    if (token) url.searchParams.set('pageToken', token)
    const res = await providerFetch(url, {
      headers: { 'x-goog-api-key': settings.key },
      credentials: 'omit',
      redirect: 'error',
      signal,
    })
    if (!res.ok)
      throw Error(
        res.status === 429
          ? 'Danh sách đang bị giới hạn. Thử lại sau.'
          : 'Không xác thực được key với Google. Kiểm tra quyền của dự án và giới hạn theo khu vực.',
      )
    const data = await res.json()
    for (const model of data.models || []) {
      if (model.supportedGenerationMethods?.includes('generateContent')) available.add(model.name)
    }
    token = data.nextPageToken
  } while (token)
  return models.filter((m) => available.has('models/' + m))
}
export async function geminiRequest(settings, body, signal) {
  check(settings)
  const m = settings.model
  return pooled(
    settings,
    'Gemini',
    m,
    (key) =>
      providerFetch(base + '/' + m + ':generateContent', {
        method: 'POST',
        credentials: 'omit',
        redirect: 'error',
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
        body: JSON.stringify(body),
        signal,
      }),
    signal,
  )
}

export async function probeModel(settings, signal) {
  const res = await geminiRequest(
    settings,
    {
      contents: [{ role: 'user', parts: [{ text: 'Reply only with the word Hello.' }] }],
      generationConfig: { maxOutputTokens: 128 },
    },
    signal,
  )
  if (!res.ok)
    throw Error(
      'Model này chưa dùng được với dự án hoặc khu vực của bạn. Kiểm tra lại trong Google AI Studio.',
    )
  const value = await res.json()
  if (!value.candidates?.some((c) => c.content?.parts?.some((p) => !p.thought && p.text?.trim())))
    throw Error('Đã gửi yêu cầu nhưng chưa có câu trả lời dạng văn bản.')
}
