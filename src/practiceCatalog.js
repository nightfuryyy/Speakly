// Public projections shared by the importer, read-only Worker and browser.
// No catalog data imports: exercise packs stay in their lazy-loaded chunks.
import { builtinId } from './builtinIds.js'
import { dictionaryUrl, trapGroups } from './wordTraps.js'
import { workTopics, splitExample } from './workVocabulary.js'
import { referenceUrl } from './soundDrillLogic.js'

export const practiceKinds = ['ipa', 'word', 'vocabulary', 'stress', 'endings', 'linking']

const text = s => typeof s === 'string' && !!s.trim() && s.length <= 1400 &&
  !/[<>\x00-\x1f]|(?:https?|mysql|blob|data):|drive\.google\.com/i.test(s)
const fields = (...values) => values.every(text)
const list = values => Array.isArray(values) && values.length > 0 && values.length <= 24 && values.every(text)
const index = (n, size) => Number.isInteger(n) && n >= 0 && n < size
function beats({ syllables, ipa }, answer) {
  if (!list(syllables) || !index(answer, syllables.length) ||
      syllables.join('') !== ipa.replace(/[ˈˌ.]/g, '')) return false
  // A monosyllable may omit primary stress. Otherwise the one primary mark
  // must precede precisely the answer syllable, even after a secondary mark.
  const parts = ipa.split('ˈ')
  if (parts.length === 1) return syllables.length === 1
  return parts.length === 2 && parts[0].replace(/[ˌ.]/g, '') === syllables.slice(0, answer).join('')
}
const guide = lang => fields(lang?.name, lang?.check, lang?.mouth, lang?.tongue,
  lang?.air, lang?.cue, lang?.mistake, lang?.bridge)
const feedback = lang => fields(lang?.meaning, lang?.trap, lang?.fix, lang?.check) &&
  (lang.note === undefined || text(lang.note))
const reference = (source, check) => typeof source === 'string' && source.length <= 512 &&
  source.startsWith('https://') && check(source) === source

export function validPractice(kind, row) {
  if (!row) return false
  const { en, vi, word, phrase, sentence, ipa, answer, choices, tokens } = row
  if (kind === 'ipa') return text(row.sound) && /^\p{L}{1,3}$/u.test(row.sound) &&
    fields(word, phrase, sentence, row.phraseVi, row.sentenceVi) && guide(en) && guide(vi)
  if (kind === 'word') return fields(word, phrase, sentence, ipa) && /^[a-z]+$/i.test(word) &&
    feedback(en) && feedback(vi) && fields(vi.phrase, vi.sentence) && beats(row, row.stress) &&
    (row.workplace === undefined || typeof row.workplace === 'boolean') &&
    text(row.group) && Object.hasOwn(trapGroups, row.group) && row.group !== 'workplace' &&
    reference(row.source, dictionaryUrl)
  if (!text(row.id) || !/^[a-z0-9-]{1,120}$/.test(row.id)) return false
  if (kind === 'vocabulary') return fields(row.topic, row.term, row.meaningVi, row.example,
    row.exampleVi, row.noteEn, row.noteVi) && Object.hasOwn(workTopics, row.topic) &&
    row.id.startsWith(row.topic + '-') && ['B1', 'B2'].includes(row.level) && !!splitExample(row)
  if (!fields(phrase, en?.focus, vi?.focus, en?.explanation, vi?.explanation) ||
      !reference(row.source, referenceUrl)) return false
  if (kind === 'linking') return fields(row.sound, en.drill, vi.drill, vi.meaning) &&
    ['consonant-vowel', 'vowel-glide'].includes(row.kind) && list(tokens) && tokens.join(' ') === phrase &&
    index(answer, tokens.length - 1) && index(row.distractor, tokens.length - 1) && answer !== row.distractor
  if (!fields(ipa, word)) return false
  if (kind === 'stress') return beats(row, answer) && row.syllables.length > 1
  return kind === 'endings' && list(choices) && choices.length === 3 && new Set(choices).size === 3 &&
    index(answer, choices.length) && ipa.endsWith(choices[answer])
}

function coaching({ mouth, tongue, air, cue, mistake, bridge }, name, check) {
  return { name, check, mouth, tongue, air, cue, mistake, bridge }
}

function explanation({ trap, fix, note }, meaning, check) {
  return { meaning, check, trap, fix, ...(note !== undefined && { note }) }
}

// Never expose arbitrary DB metadata, including nested keys on bilingual notes.
function project({ kind, slug, title_en: title, title_vi: vi, level, metadata: m, segments, exercises }) {
  const [s, phrase, sentence] = segments
  const [{ kind: type, prompt_en: checkEn, prompt_vi: checkVi, metadata: q }] = exercises
  if (kind === 'ipa' || kind === 'word') {
    if (segments.length !== 3 || type !== 'self-check') throw Error('Invalid practice')
    const base = { word: s.text_en, phrase: phrase.text_en, sentence: sentence.text_en }
    if (kind === 'ipa') return {
      ...base, sound: s.ipa, phraseVi: phrase.text_vi, sentenceVi: sentence.text_vi,
      en: coaching(m.en, title, checkEn), vi: coaching(m.vi, vi, checkVi),
    }
    if (s.text_en !== title || s.text_vi !== vi) throw Error('Invalid word')
    return {
      ...base, ipa: s.ipa, group: m.group, source: m.source,
      ...(m.workplace !== undefined && { workplace: m.workplace }),
      syllables: s.metadata.syllables, stress: s.metadata.stress,
      en: explanation(q.en, s.metadata.meaningEn, checkEn),
      vi: { ...explanation(q.vi, vi, checkVi), phrase: phrase.text_vi, sentence: sentence.text_vi },
    }
  }
  if (segments.length !== 1) throw Error('Invalid practice')
  if (kind === 'vocabulary') {
    const row = { id: slug, topic: m.topic, term: title, meaningVi: vi, level,
      example: s.text_en, exampleVi: s.text_vi, noteEn: s.metadata.noteEn, noteVi: s.tip_vi }
    const parts = splitExample(row)
    if (type !== 'recall' || !parts || checkVi !== vi || checkEn !== parts[0] + '____' + parts[2])
      throw Error('Invalid cloze')
    return row
  }
  if (type !== kind || (kind === 'linking' && title !== s.text_en)) throw Error('Invalid question')
  const base = { id: slug, phrase: s.text_en, answer: q.answer, source: m.source,
    en: { focus: checkEn, explanation: q.explanationEn },
    vi: { focus: checkVi, explanation: q.explanationVi },
  }
  if (kind === 'linking') return {
    ...base, sound: s.ipa, kind: s.metadata.kind, tokens: s.metadata.tokens, distractor: q.distractor,
    en: { ...base.en, drill: q.drillEn }, vi: { ...base.vi, drill: q.drillVi, meaning: s.text_vi },
  }
  return { ...base, word: title, ipa: s.ipa,
    ...(kind === 'stress' ? { syllables: q.syllables } : { choices: q.choices }) }
}

export function toPractice(item) {
  if (item.exercises.length !== 1 || item.media.length || item.parent_id !== null)
    throw Error('Invalid practice')
  const row = project(item)
  if (!validPractice(item.kind, row) || builtinId(item.kind, row) !== item.id)
    throw Error('Invalid practice')
  return row
}
