export function readKeys(source) {
  const groups = { gemini: [], groq: [] }
  const byIndex = new Map()
  let chosen
  for (const raw of source.split(/\r?\n/)) {
    const line = raw.trim().replace(/\\$/, '')
    const index = line.trim().match(/^GROQ_TTS_KEY_INDEX=(\d+)$/)
    if (index) {
      chosen = +index[1]
      continue
    }
    const match = line
      .trim()
      .match(/^(GEMINI|GROQ)_API_KEY(?:_(\d+))?\s*=\s*["']?([a-zA-Z0-9_.-]+)["']?\s*(?:#.*)?$/)
    if (!match) continue
    const [, kind, number, key] = match
    if ((kind === 'GROQ' && !key.startsWith('gsk_')) || (kind === 'GEMINI' && !/^(AQ\.|AIza)/.test(key)))
      continue
    const pool = groups[kind.toLowerCase()]
    if (kind === 'GROQ') byIndex.set(Number(number || 1), key)
    if (!pool.includes(key)) pool.push(key)
  }
  if (chosen && byIndex.has(chosen)) groups.orpheus = groups.groq.indexOf(byIndex.get(chosen)) + 1
  return groups
}
export function formatEnv({ gemini, groq, orpheus }) {
  return (
    [
      gemini.map((k, i) => 'GEMINI_API_KEY_' + (i + 1) + '=' + k),
      groq.map((k, i) => 'GROQ_API_KEY_' + (i + 1) + '=' + k),
      orpheus > 0 && orpheus <= groq.length ? ['GROQ_TTS_KEY_INDEX=' + orpheus] : [],
    ]
      .flat()
      .join('\n') + '\n'
  )
}
