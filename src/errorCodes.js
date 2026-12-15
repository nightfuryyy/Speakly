// A closed vocabulary shared by the browser and both private relays. Never
// derive an event field by slicing an arbitrary URL, exception or user input.
const google = 'https://generativelanguage.googleapis.com/v1beta/'
const groq = 'https://api.groq.com/openai/v1/'
const operations = new Map([
  ['gemini_transcribe', ['gemini', 'gemini-transcribe-1']],
  ['gemini_live', ['gemini', 'gemini-transcribe-live-1']],
  ['gemini_speech', ['gemini', 'gemini-3.8-flash-lite-tts']],
  ['gemini_models', ['gemini']],
  ['gemini_generate', ['gemini']],
  ['groq_transcribe', ['groq', 'whisper-large-v3-turbo']],
  ['groq_speech', ['groq', 'canopylabs/orpheus-v1-english']],
  ['groq_chat', ['groq', 'qwen/qwen3.8-27b']],
  ['openrouter_chat', ['openrouter', 'openrouter/free']],
])

export function providerOperation(url, model) {
  if (url === google + 'interactions')
    return model === 'gemini-3.8-flash-lite-tts' ? 'gemini_speech' : 'gemini_transcribe'
  if (url === google + 'auth_tokens') return 'gemini_live'
  if (url.startsWith(google + 'models?')) return 'gemini_models'
  if (url.startsWith(google + 'models/') && url.endsWith(':generateContent')) return 'gemini_generate'
  if (url === groq + 'audio/transcriptions') return 'groq_transcribe'
  if (url === groq + 'audio/speech') return 'groq_speech'
  if (url === groq + 'chat/completions') return 'groq_chat'
  if (url === 'https://openrouter.ai/api/v1/chat/completions') return 'openrouter_chat'
  return 'provider'
}

export const providerDetails = operation => operations.get(operation) || []

const browserOperations = new Set(['app', 'microphone', 'audio', 'feedback', 'interview', 'dialogue', 'guide', 'voice'])
const browserCodes = new Set(['exception', 'rejection', 'denied', 'unavailable', 'interrupted', 'decode', 'timeout'])

// Reject, rather than clean up, any unexpected value or extra field. Status
// is the only number accepted. No arbitrary message, location, ID or stack.
export function validClientError(event) {
  if (!event || typeof event !== 'object' || Array.isArray(event)) return false
  const { code, operation, transport, status } = event
  if (Object.keys(event).some(k => !['code', 'operation', 'transport', 'status'].includes(k))) return false
  if (code === 'http') {
    if (!Number.isInteger(status) || status < 400 || status > 599) return false
  } else if (status !== undefined) return false
  if (transport === 'browser') return browserCodes.has(code) && browserOperations.has(operation)
  return ['direct', 'relay'].includes(transport) &&
    ['http', 'network', 'decode', 'timeout'].includes(code) &&
    (operations.has(operation) || (transport === 'relay' && operation === 'config'))
}
