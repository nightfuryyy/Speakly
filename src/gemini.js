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
function generate(model, key, body, signal) {
  return providerFetch(base + '/' + model + ':generateContent', {
    method: 'POST',
    credentials: 'omit',
    redirect: 'error',
    headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
    body: JSON.stringify(body),
    signal,
  })
}

export async function geminiRequest(settings, body, signal, recording) {
  check(settings)
  const model = settings.model
  return pooled(settings, 'Gemini', model, (key) => generate(model, key, body, signal), signal, {
    generation: true, recording,
  })
}

export const groqCoachModel = 'qwen/qwen3.8-27b'

export function canUseGroqBackup(settings) {
  return Boolean(settings.provider === 'gemini' && settings.confirmed && settings.key &&
    settings.groqConfirmed && settings.groq?.some(Boolean) && settings.groqFallback !== false)
}

// Separate text-only request. Do not pass the Gemini parts, audio, video,
// progress, guide context or the user's preferred model to Groq.
function groqText(key, prompt, signal) {
  return providerFetch('https://api.groq.com/openai/v1/chat/completions', {
    method: 'POST',
    credentials: 'omit',
    redirect: 'error',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + key },
    signal,
    body: JSON.stringify({
      model: groqCoachModel,
      messages: [{ role: 'user', content: prompt }],
      response_format: { type: 'json_object' },
      temperature: 0.25,
      reasoning_effort: 'none',
      max_completion_tokens: 2048,
    }),
  })
}

// Text-only feedback after Groq transcription or a recoverable Gemini failure.
// This path cannot accept audio or call Gemini.
export async function groqCoachRequest(settings, prompt, signal, recording) {
  return {
    response: await pooled(settings, 'Groq', groqCoachModel,
      (key) => groqText(key, prompt, signal), signal, { coaching: true, limit: 1, recording }),
    model: groqCoachModel,
    provider: 'Groq',
  }
}

function coachBody(model, parts) {
  return {
    contents: [{ role: 'user', parts }],
    generationConfig: {
      responseMimeType: 'application/json',
      ...(model === hydrogen ? { thinkingConfig: { thinkingLevel: 'LOW' } } : {}),
    },
  }
}

// Exactly one attempt. Audio retries use the recording controller rather
// than recursively entering the text/model fallback below.
export async function geminiRecordingRequest(settings, parts, signal, recording) {
  const model = settings.model
  return {
    response: await geminiRequest(settings, coachBody(model, parts), signal, recording),
    model, provider: 'Gemini',
  }
}

// Feedback, interview questions and dialogue exercises allow text failover.
// Probes, captions, audio uploads, Live and TTS never use this fallback.
// One action: <= 2 Gemini attempts and <= 3 total, under one caller deadline.
export async function coachRequest(settings, parts, signal, textPrompt) {
  check(settings)
  signal?.throwIfAborted()
  const eligible = models.filter((m) => !settings.available || settings.available.includes(m))
  if (!eligible.includes(settings.model))
    throw Error('Không tìm thấy mô hình khả dụng. Hãy kiểm tra cài đặt nhà cung cấp.')
  const fallback = eligible.find((m) => m !== settings.model)
  let sends = 0, keyIndex
  for (const model of [settings.model, fallback].filter(Boolean)) {
    const body = coachBody(model, parts)
    let response
    try {
      response = await pooled(
        settings, 'Gemini', model,
        (key, index) => {
          keyIndex = index
          sends++
          return generate(model, key, body, signal)
        },
        signal,
        { coaching: true, limit: 2 - sends, keyIndex },
      )
    } catch (error) {
      signal?.throwIfAborted()
      const { scope, status } = error.cause || {}
      if (![429, 503].includes(status) || !['model', 'project', 'global'].includes(scope)) throw error
      if (scope === 'model' && fallback && model !== fallback && sends < 2) continue
      if (!canUseGroqBackup(settings) || typeof textPrompt !== 'string' || !textPrompt.trim()) throw error
      const response = await pooled(
        settings, 'Groq', groqCoachModel,
        (key) => groqText(key, textPrompt, signal),
        signal,
        { coaching: true, limit: 3 - sends },
      )
      return { response, model: groqCoachModel, provider: 'Groq' }
    }
    // A failed Groq request must never re-enter the Gemini retry loop.
    if (response.status === 400 && canUseGroqBackup(settings) &&
        typeof textPrompt === 'string' && textPrompt.trim() &&
        (await response.clone().json().catch(() => null))?.error?.reason === 'region') {
      signal?.throwIfAborted()
      return groqCoachRequest(settings, textPrompt, signal)
    }
    return { response, model, provider: 'Gemini' }
  }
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
