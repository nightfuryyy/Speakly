import { builtinId } from './builtinIds.js'
import { practiceKinds } from './practiceCatalog.js'
import { validExercise, validId } from './contentContract.js'

export const sourceKey = 'speakly-content-source'

export function selectedSource() {
  try {
    if (location.protocol !== 'file:' && !window.speaklyAudio &&
        localStorage.getItem(sourceKey) === 'tidb') return 'tidb'
  } catch {}
  return 'offline'
}

export function rememberSource(source) {
  try {
    if (source === 'tidb') localStorage.setItem(sourceKey, source)
    else localStorage.removeItem(sourceKey)
  } catch {}
}

export async function requestPage(kind, after, signal) {
  const params = new URLSearchParams({ kind })
  if (after) params.set('after', after)
  const response = await fetch('/__speakly/content?' + params, {
    method: 'GET', credentials: 'same-origin', cache: 'no-store',
    referrerPolicy: 'no-referrer', redirect: 'error', signal,
  })
  if (!response.headers.get('content-type')?.startsWith('application/json'))
    throw Error('not_configured')
  const page = await response.json()
  if (!response.ok) throw Error(page?.error === 'not_configured' ? 'not_configured' : 'unavailable')
  if (page?.kind !== kind || !Array.isArray(page.items) || page.items.length > 24 ||
      (page.next !== null && (typeof page.next !== 'string' || page.next.length > 160 || page.next === after)))
    throw Error('invalid_page')
  return page
}

// A slot in the bundled catalog is never reassigned by SQL sort order. Unknown
// remote items append; their review keys use their immutable ID, not that slot.
export function mergePage(kind, bundled, page, previous) {
  const slots = new Map(bundled.map((item, i) => [builtinId(kind, item, i), i]))
  const content = [...(previous?.content ?? bundled)]
  const loaded = new Set(previous?.loaded)
  let skipped = (previous?.skipped || 0) + (page.skipped || 0)
  for (const row of page.items) {
    try {
      const { id, exercise } = row
      const slot = slots.get(id)
      if (!validId(kind, id) || loaded.has(id) || !validExercise(kind, exercise) ||
          (exercise.id != null && id !== kind + ':' + exercise.id)) throw Error()
      if (practiceKinds.includes(kind) && (builtinId(kind, exercise) !== id ||
          (kind === 'ipa' && slot === undefined))) throw Error()
      const item = { ...exercise }
      if (kind === 'topic') {
        // Existing positions map directly to saved sentences and starter cards.
        const original = bundled[slot]
        if (original && (original.lines.length !== item.lines.length ||
            original.lines.some(([en], i) => item.lines[i][0] !== en))) throw Error()
        if (original) delete item.progressId
        else item.progressId = id
        if (row.preset) item.preset = row.preset
        item.examples = Object.fromEntries((row.examples || []).filter(([n, text]) =>
          Number.isInteger(n) && item.lines[n] && typeof text === 'string' && text.trim()))
      }
      if (['film', 'passage', 'lesson'].includes(kind)) item.catalogId = id
      if (kind === 'passage' && (slot === undefined || bundled[slot].lines.join(' ') !== item.lines.join(' ')))
        item.deviceVoiceOnly = true
      if (slot === undefined) content.push(item)
      else content[slot] = item
      loaded.add(id)
    } catch {
      skipped++
    }
  }
  return { content, loaded, skipped, next: page.next, error: null }
}

export function sentenceKey(topic, slot, line) {
  return topic.progressId ? topic.progressId + ':' + line : slot + '-' + line
}

export function sentenceIndex(topics) {
  return Object.fromEntries(topics.flatMap((topic, slot) =>
    topic.lines.map(([english, ipa, vietnamese, tip], line) => {
      const id = sentenceKey(topic, slot, line)
      return [id, { id, slot, line, english, ipa, vietnamese, tip, topic: topic.name }]
    }),
  ))
}

// Resolve on every catalog update: a dialogue can arrive *before* its film.
// Only the shipped film list has stable numeric slots. Never use a remote
// sort position as a fallback for an unknown or not-yet-loaded parent ID.
export function resolveDialogues(films, dialogues, bundledFilms, bundledDialogues) {
  const slots = new Map(films.map((film, i) => [film.catalogId || builtinId('film', film, i), i]))
  return dialogues.flatMap((dialogue, i) => {
    const slot = dialogue.filmId == null
      ? (bundledFilms[dialogue.film] ? dialogue.film : undefined)
      : slots.get(dialogue.filmId)
    if (slot === undefined) return bundledDialogues[i] ? [bundledDialogues[i]] : []
    return [{ ...dialogue, film: slot }]
  })
}
