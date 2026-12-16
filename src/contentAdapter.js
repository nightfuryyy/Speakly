// Convert a published item with ordered, joined children back into the same
// public shape consumed by the offline exercises. Never spread database rows
// onto UI objects: provider-only fields and attribution metadata stay separate.
import { practiceKinds, toPractice } from './practiceCatalog.js'

export function toExercise(item) {
  if (practiceKinds.includes(item.kind)) return toPractice(item)
  const { kind, slug, title_en, title_vi, level, metadata: m, segments, exercises, media } = item
  const title = title_vi ?? title_en
  const track = (role, position = 0) =>
    media.find((a) => a.role === role && a.position === position)?.url
  const lines = () => segments.map((s) => s.text_en)
  const first = segments[0]
  const prompt = exercises[0]
  switch (kind) {
    case 'topic':
      return {
        name: title,
        level,
        role: m.role,
        lines: segments.map((s) => [s.text_en, s.ipa, s.text_vi, s.tip_vi]),
        questions: exercises
          .filter((q) => q.kind === 'roleplay')
          .map((q) => ({
            en: q.prompt_en,
            vi: q.prompt_vi,
            hint: q.metadata.hint,
          })),
      }
    case 'film':
      return {
        title: title_en ?? title,
        year: m.year,
        source: m.source,
        sourceLabel: m.sourceLabel,
        credit: m.credit,
        license: m.license,
        licenseUrl: m.licenseUrl,
        ...(m.releaseUrl && { releaseUrl: m.releaseUrl }),
        cues: segments.map((s) => ({
          start: s.start_ms / 1000,
          end: s.end_ms / 1000,
          text: s.text_en,
          vi: s.text_vi,
          origin: s.metadata.origin,
          phrase: s.metadata.phrase,
          words: s.metadata.words.map(({ word, start, end, estimated }) => ({
            word,
            start,
            end,
            ...(estimated != null && { estimated: Boolean(estimated) }),
          })),
          url: track('segment', s.position),
        })),
      }
    case 'dialogue':
      return { filmId: item.parent_id, start: m.start, url: track('audio'), lines: lines() }
    case 'song':
      return {
        id: slug,
        title: title_en ?? title,
        level,
        topic: m.topic,
        promptVI: m.promptVI,
        phrases: m.phrases.map(({ en, vi }) => ({ en, vi })),
        lines: segments.map((s) => ({ en: s.text_en, vi: s.text_vi })),
        cloze: exercises
          .filter((q) => q.kind === 'cloze')
          .map(({ metadata: q }) => ({
            lineIndex: q.lineIndex,
            answer: q.answer,
            choices: q.choices,
          })),
        ...(m.audio
          ? {
              audio: {
                file: track('audio')?.match(/^\/audio\/songs\/([A-Za-z0-9_-]+\.mp3)$/)?.[1],
                credit: m.audio.credit,
                source: m.audio.source,
                licenseUrl: m.audio.licenseUrl,
                starts: segments.map((s) => s.start_ms / 1000),
              },
            }
          : { bpm: m.bpm, melody: m.melody }),
      }
    case 'passage':
      return {
        title,
        level,
        tip: m.tip,
        lines: lines(),
        ...(m.deviceVoiceOnly != null && { deviceVoiceOnly: m.deviceVoiceOnly }),
      }
    case 'interview':
      return {
        id: slug,
        title,
        questions: exercises.map((q) => ({
          en: q.prompt_en,
          vi: q.prompt_vi,
          tip: q.metadata.tip,
          example: q.metadata.example,
        })),
      }
    case 'lesson':
      return {
        id: slug,
        title,
        ...(level && { level }),
        ...(m.category && { category: m.category }),
        text: first.text_en,
        tip: first.tip_vi,
        question: prompt.prompt_en,
        phrase: m.phrase,
        meaning: m.meaning,
      }
    case 'situation':
      return {
        id: slug,
        title,
        level,
        role: m.role,
        line: first.text_en,
        text: first.text_en,
        tip: first.tip_vi,
        phrase: m.phrase,
        category: m.category,
        question: prompt.prompt_en,
        goal: prompt.prompt_vi,
        starter: prompt.metadata.starter,
        answer: prompt.metadata.answer,
        recall: prompt.metadata.recall,
      }
    case 'watch':
      return {
        title,
        level,
        url: m.url,
        kind: m.kind,
        source: m.source,
        access: m.access,
        situation: m.situation,
        task: prompt.prompt_en,
      }
    default:
      throw new TypeError('Unsupported exercise kind')
  }
}
