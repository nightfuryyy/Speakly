import { localClips } from './dictation.js'
import { captionRows, filmRows, sceneInput, sceneClips, transcriptBatches } from './segmentDialogue.js'
import filmAlignment from './film-caption-times.json'

export const mistakesKey = 'speakly-dictation-mistakes'
export const mistakesLimit = 12

export function exerciseKey(clip, movie, dialogue) {
  return JSON.stringify([movie?.id ?? null, dialogue, clip.semanticId ?? (movie ? clip.index : clip.url)])
}

export function dictationBank(films, dialogues) {
  const examples = dialogues.map((d) => ({ ...d, title: films[d.film].title }))
  const singles = films.flatMap((f, film) =>
    f.cues.map((c) => ({ ...c, film, title: f.title, lines: [c.text] })),
  )
  const bundledExercises = new Map(
    [
      [true, examples],
      [false, singles],
    ].flatMap(([dialogue, clips]) =>
      clips.map((clip) => [exerciseKey(clip, null, dialogue), { clip, movie: null, dialogue }]),
    ),
  )
  return { examples, singles, bundledExercises }
}

export function loadMistakes() {
  try {
    const saved = JSON.parse(localStorage.getItem(mistakesKey))
    if (Array.isArray(saved))
      return saved
        .filter((r) => typeof r?.key === 'string' && Array.isArray(r.wordIndexes))
        .slice(0, mistakesLimit)
        .map(({ key, wordIndexes }) => ({
          key,
          wordIndexes: wordIndexes.filter((i) => Number.isInteger(i) && i >= 0),
        }))
  } catch {}
  return []
}

export function mistakeCount(movie, offset, bank) {
  const mistakes = loadMistakes()
  if (!mistakes.length) return 0
  const exercises = availableExercises(movie, offset, bank, loadGroups())
  return mistakes.filter(({ key }) => exercises.has(key)).length
}

// The due count and the review queue must resolve exactly the same clips,
// including cached scenes even when the source picker is on "all".
export function availableExercises(localMovie, offset, bank, groups) {
  if (!localMovie && !groups.size) return bank.bundledExercises
  const available = new Map(bank.bundledExercises)
  function add(clip, movie, dialogue) {
    available.set(exerciseKey(clip, movie, dialogue), { clip, movie, dialogue })
  }
  function addScenes(rows, movie) {
    const whole = Boolean(movie?.youtube)
    const input = sceneInput(rows, whole)
    const plan = groups.get(segmentFingerprint(input.rows))
    if (!plan?.ranges?.length) return
    const limit = whole ? transcriptBatches(input.rows).length * 20 : 3
    for (const { clip } of sceneClips(input, plan.ranges, limit)) add(clip, movie, true)
  }
  if (localMovie) {
    for (const dialogue of [false, true])
      for (const clip of localClips(localMovie, offset, dialogue)) add(clip, localMovie, dialogue)
    if (groups.size) addScenes(captionRows(localMovie, offset), localMovie)
  }
  if (groups.size) {
    const films = new Map()
    for (const clip of bank.examples) {
      if (!films.has(clip.film)) films.set(clip.film, [])
      films.get(clip.film).push(clip)
    }
    for (const clips of films.values()) addScenes(filmRows(clips, filmAlignment), null)
  }
  return available
}

export const groupingKey = 'speakly-dialogue-scenes-v4'
export function loadGroups() {
  try { return new Map(JSON.parse(localStorage.getItem(groupingKey)) || []) } catch { return new Map() }
}
export function segmentFingerprint(rows) {
  // Cache only the numeric boundaries, not a copy of captions or credentials.
  let hash = 2166136261
  for (const row of rows) for (const c of JSON.stringify([row.track, row.index, row.start, row.end, row.text, row.turn]))
    hash = Math.imul(hash ^ c.charCodeAt(0), 16777619)
  return rows.length + ':' + (hash >>> 0).toString(36)
}
