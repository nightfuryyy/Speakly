// Prefix checks prevent an accidental paste into the wrong provider. They
// do not authenticate a key or establish entitlement to a free plan.
const formats = {
  gemini: /^(?:AIza|AQ\.)[a-zA-Z0-9._-]+$/,
  groq: /^gsk_[a-zA-Z0-9_-]+$/,
  router: /^sk-or-[a-zA-Z0-9_-]+$/,
}
export const nativeKeyMessage = 'Key không đúng định dạng cho nhà cung cấp đã chọn. Hãy kiểm tra lại nơi cấp key.'
export const isSlot = key => typeof key === 'string' && /^server-(gemini|groq)-[1-9]\d*$/.test(key)
export function nativeKeyValid(provider, key, managed = false) {
  if (typeof key !== 'string' || key.length > 400 || !Object.hasOwn(formats, provider)) return false
  if (isSlot(key)) return managed && provider !== 'router' && key.startsWith('server-' + provider + '-')
  return formats[provider].test(key)
}
