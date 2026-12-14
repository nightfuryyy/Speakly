// Word-level Levenshtein alignment. Prefer preserving exact matches when
// two paths cost the same, so a missed word doesn't spoil the rest of a line.
export function words(text) {
  return text.normalize('NFKC').match(/[\p{L}\p{N}]+(?:['’‘ʼ][\p{L}\p{N}]+)*/gu) ?? []
}
const normalize = (w) =>
  w
    .toLowerCase()
    .replace(/['’‘ʼ]/g, '')
    .replace(/^travelling$/, 'traveling')
export function scoreText(lines, answer) {
  const reference = lines.flatMap(words)
  const entered = words(answer)
  const x = reference.map(normalize),
    y = entered.map(normalize)
  const width = y.length + 1
  const path = new Uint8Array((x.length + 1) * width)
  // One edit costs more than all possible match bonuses combined.
  const cost = Math.min(x.length, y.length) + 1
  let row = Array.from({ length: width }, (_, j) => j * cost)
  for (let i = 1; i <= x.length; i++) {
    const next = [i * cost]
    for (let j = 1; j <= y.length; j++) {
      const equal = x[i - 1] === y[j - 1]
      const diagonal = row[j - 1] + (equal ? -1 : cost)
      const missing = row[j] + cost,
        extra = next[j - 1] + cost
      const value = Math.min(diagonal, missing, extra)
      next[j] = value
      path[i * width + j] = value === diagonal ? (equal ? 0 : 1) : value === missing ? 2 : 3
    }
    row = next
  }
  let i = x.length,
    j = y.length
  const edits = [],
    totals = { correct: 0, wrong: 0, missing: 0, extra: 0 }
  while (i || j) {
    const op = i === 0 ? 3 : j === 0 ? 2 : path[i * width + j]
    const type = ['correct', 'wrong', 'missing', 'extra'][op]
    totals[type]++
    edits.push({
      type,
      expected: op === 3 ? null : reference[--i],
      actual: op === 2 ? null : entered[--j],
    })
  }
  const errors = totals.missing + totals.extra + totals.wrong
  const score = Math.round(100 * (1 - errors / Math.max(1, x.length, y.length)))
  return { score, edits: edits.reverse(), totals }
}

// Build a set of short consecutive passages, never stitching unrelated lines.
export function localClips(movie, offset, dialogue) {
  const result = []
  const cues = movie.cues,
    duration = movie.media?.duration ?? Infinity
  for (let i = 0; i < cues.length; i++) {
    const start = cues[i].start + offset
    let end = cues[i].end + offset
    if (start < 0 || end > duration + 0.02 || end - start > 24) continue
    const lines = [cues[i].text]
    if (dialogue) {
      for (let j = i + 1; j < cues.length && lines.length < 4; j++) {
        const next = cues[j]
        if (
          next.start + offset - end > 1.8 ||
          next.end + offset - start > 22 ||
          next.end + offset > duration
        )
          break
        lines.push(next.text)
        end = Math.max(next.end + offset, end)
        if (end - start >= 8) break
      }
      if (lines.length === 1) continue
    }
    if (lines.join(' ').length <= 850)
      result.push({
        index: i,
        id: 'local-' + movie.id + '-' + i,
        start,
        end,
        lines,
        title: movie.title,
      })
  }
  return result
}
export function shuffle(size, previous = -1) {
  const order = Array.from({ length: size }, (_, i) => i)
  for (let i = size - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1))
    ;[order[i], order[j]] = [order[j], order[i]]
  }
  if (size > 1 && order[0] === previous) [order[0], order[1]] = [order[1], order[0]]
  return order
}

// Dictation accepts common written forms of the same spoken words.
// Keep pronunciation comparison and word-level timing indexes strict.
export function scoreListening(reference, typed) {
  const equivalents = [
    [/\bHow['’]d it happen\b/i, /\bhow did it happen\b/gi, "how'd it happen"],
    [/\bwanna\b/i, /\bwant to\b/gi, 'wanna'],
    [/\bJune 22nd\b/i, /\bjune (?:twenty[ -]second|22)\b/gi, 'June 22nd'],
    [/\bJune 15th\b/i, /\bjune (?:fifteenth|15)\b/gi, 'June 15th'],
    [/\b1666\b/, /\bsixteen sixty[ -]six\b/gi, '1666'],
  ]
  let normalized = typed
  for (const [target, pattern, preferred] of equivalents)
    if (target.test(reference)) normalized = normalized.replace(pattern, preferred)
  const original = scoreText([reference], typed)
  if (normalized === typed) return original
  const alternate = scoreText([reference], normalized)
  return alternate.score > original.score ? alternate : original
}
