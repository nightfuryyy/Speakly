// Display hints only: filtering, saved preferences and request payloads use raw CEFR IDs.
export const IELTS_CEFR_SOURCE = 'https://ielts.org/news-and-insights/finding-the-right-english-proficiency-test-for-you'

export function ieltsReference(level) {
  if (level === 'B1') return 'IELTS ≈4.0–5.0'
  if (level === 'B2') return 'IELTS ≈5.5–6.5'
  if (level === 'A2') return 'IELTS —'
  return ''
}

export function cefrLabel(level) {
  const reference = ieltsReference(level)
  return reference ? level + ' · ' + reference : level
}
