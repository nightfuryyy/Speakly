// The importer deliberately has NO file/URL, browser backup, or pack input.
// Every source below is part of the distributable, offline curriculum.
import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { topics } from '../../src/lessons.js'
import { passages } from '../../src/passages.js'
import { interviewTracks } from '../../src/interviewBank.js'
import { situations } from '../../src/situations.js'
import { starterExamples, studyLessons, roleplayPresets } from '../../src/studyLessons.js'
import { watchSources } from '../../src/watchSources.js'
import { recordedTopics, topicAudio } from '../../src/topicAudio.js'
import { lineStarts } from '../../src/songAudio.js'
import { builtinId, builtinSlug } from '../../src/builtinIds.js'
import { appendPractice } from './practice.js'
import { validateManifest } from './validate.js'

const catalog = (file) => JSON.parse(readFileSync(new URL('../../src/' + file, import.meta.url), 'utf8'))
const films = [...catalog('films.json'), ...catalog('modernFilms.json')]
const dialogues = catalog('dialogues.json')
const songs = catalog('songs.json')
const ms = (seconds) => Math.round(seconds * 1000)
const filmCredits = '/film-credits.txt'
const songCredits = '/audio/songs/CREDITS.txt'
const voiceCredits = '/licenses.txt'
const origin = 'speakly-builtin'

export function buildManifest() {
  const assets = new Map()
  const manifest = {
    content_items: [],
    content_segments: [],
    content_exercises: [],
    media_assets: [],
    content_media: [],
  }

  function item(kind, source, index, fields, metadata) {
    const id = builtinId(kind, source, index)
    manifest.content_items.push({
      id,
      kind,
      slug: builtinSlug(kind, source, index),
      parent_id: null,
      title_en: null,
      title_vi: null,
      level: source.level ?? null,
      sort_order: index,
      status: 'published',
      version: 1,
      ...fields,
      metadata: { origin, legacyIndex: index, ...metadata },
    })
    let segmentPosition = 0
    let exercisePosition = 0
    return {
      segment(text_en, fields = {}) {
        manifest.content_segments.push({
          content_id: id,
          position: segmentPosition++,
          text_en,
          text_vi: null,
          speaker: null,
          ipa: null,
          tip_vi: null,
          start_ms: null,
          end_ms: null,
          metadata: {},
          ...fields,
        })
      },
      exercise(kind, prompt_en, prompt_vi = null, metadata = {}) {
        manifest.content_exercises.push({
          content_id: id,
          position: exercisePosition++,
          kind,
          prompt_en,
          prompt_vi,
          metadata,
        })
      },
      audio(role, position, url, credits = voiceCredits) {
        if (!assets.has(url)) {
          const asset = {
            id: 'audio:' + url.slice('/audio/'.length, -4).replaceAll('/', '-'),
            kind: 'audio',
            url,
            mime_type: 'audio/mpeg',
            duration_ms: null,
            metadata: { origin, credits },
          }
          manifest.media_assets.push(asset)
          assets.set(url, asset)
        }
        manifest.content_media.push({ content_id: id, role, position, asset_id: assets.get(url).id })
      },
    }
  }

  topics.forEach((topic, i) => {
    const preset = roleplayPresets[i]
    const details = { role: topic.role }
    if (preset) {
      const { id, title, summary, role, goal } = preset
      details.roleplayPreset = { id, title, summary, role, goal }
    }
    const row = item('topic', topic, i, { title_vi: topic.name }, details)
    const words = new Set()
    topic.lines.forEach(([en, ipa, vi, tip], j) => {
      row.segment(en, { ipa, text_vi: vi, tip_vi: tip })
      if (i < recordedTopics) {
        row.audio('segment', j, topicAudio(i + '-' + j))
        for (const word of en
          .toLowerCase()
          .replace(/['’]/g, '')
          .match(/[a-z]+/g))
          words.add(word)
      }
    })
    Array.from(words).forEach((word, j) => row.audio('word', j, '/audio/words/' + word + '.mp3'))
    topic.questions.forEach(({ en, vi, hint }, j) => {
      row.exercise('roleplay', en, vi, { hint })
      if (i < recordedTopics) row.audio('exercise', j, topicAudio(i + '-q' + j))
    })
    for (const [slot, lineIndex, example] of starterExamples) {
      if (i === slot)
        row.exercise('flashcard', example, null, { id: 'starter-' + i + '-' + lineIndex, lineIndex })
    }
    if (preset) for (const prompt of preset.prompts) row.exercise('scenario', prompt)
  })

  films.forEach((film, i) => {
    const { title, year, source, sourceLabel, credit, license, licenseUrl, releaseUrl, cues } = film
    const row = item(
      'film',
      film,
      i,
      { title_en: title },
      {
        year,
        source,
        sourceLabel,
        credit,
        license,
        licenseUrl,
        ...(releaseUrl && { releaseUrl }),
        credits: filmCredits,
      },
    )
    cues.forEach(({ text, vi, start, end, words, phrase, origin, url }, j) => {
      row.segment(text, {
        text_vi: vi,
        start_ms: ms(start),
        end_ms: ms(end),
        metadata: { words, phrase, origin },
      })
      row.audio('segment', j, url, filmCredits)
    })
  })
  dialogues.forEach((d, i) => {
    const film = films[d.film]
    const row = item(
      'dialogue',
      d,
      i,
      {
        title_en: film.title,
        parent_id: builtinId('film', film, d.film),
      },
      { film: d.film, start: d.start, credits: filmCredits },
    )
    // Only the start of this entire audio clip is known, not individual turns.
    d.lines.forEach((en) => row.segment(en))
    row.audio('audio', 0, d.url, filmCredits)
  })

  songs.forEach((song, i) => {
    const { title, topic, bpm, melody, audio, lines, phrases, cloze, promptVI } = song
    const row = item(
      'song',
      song,
      i,
      { title_en: title },
      {
        topic,
        phrases,
        promptVI,
        credits: songCredits,
        ...(audio
          ? {
              audio: {
                source: audio.source,
                credit: audio.credit,
                licenseUrl: audio.licenseUrl,
              },
            }
          : { bpm, melody }),
      },
    )
    if (audio) row.audio('audio', 0, '/audio/songs/' + audio.file, songCredits)
    const starts = lineStarts(song).map(ms)
    lines.forEach(({ en, vi }, j) =>
      row.segment(en, {
        text_vi: vi,
        start_ms: starts[j],
        end_ms: starts[j + 1] ?? null,
      }),
    )
    for (const { lineIndex, answer, choices } of cloze) {
      row.exercise('cloze', lines[lineIndex].en.replace(answer, '____'), null, {
        lineIndex,
        answer,
        choices,
      })
    }
  })

  passages.forEach((passage, i) => {
    const { title, tip, lines, deviceVoiceOnly } = passage
    const row = item(
      'passage',
      passage,
      i,
      { title_vi: title },
      {
        tip,
        ...(deviceVoiceOnly != null && { deviceVoiceOnly }),
      },
    )
    const prefix = '/audio/reading/' + i + '-'
    if (!deviceVoiceOnly) row.audio('audio', 0, prefix + 'all.mp3')
    lines.forEach((en, j) => {
      row.segment(en)
      if (!deviceVoiceOnly) row.audio('segment', j, prefix + j + '.mp3')
    })
  })
  interviewTracks.forEach((track, i) => {
    const row = item('interview', track, i, { title_vi: track.title })
    track.questions.forEach(({ en, vi, tip, example }, j) => {
      row.exercise('interview', en, vi, { tip, example })
      row.audio('exercise', j, '/audio/interview/' + track.id + '-' + j + '.mp3')
    })
  })
  studyLessons.forEach((lesson, i) => {
    const { title, text, tip, phrase, meaning, question } = lesson
    const row = item('lesson', lesson, i, { title_vi: title }, {
      phrase, meaning, ...(lesson.category && { category: lesson.category }),
    })
    row.segment(text, { tip_vi: tip })
    row.exercise('speaking', question)
  })
  situations.forEach((scene, i) => {
    const { title, role, phrase, category, line, tip, question, goal, starter, answer, recall } = scene
    const parent = topics.findIndex((t) => t.name === title)
    const row = item(
      'situation',
      scene,
      i,
      {
        title_vi: title,
        parent_id: builtinId('topic', topics[parent], parent),
      },
      { role, phrase, category },
    )
    row.segment(line, { tip_vi: tip })
    row.exercise('speaking', question, goal, { starter, answer, recall })
  })
  watchSources.forEach((watch, i) => {
    // Original prompts and official outbound links, never the linked content.
    const { title, url, kind, source, access, situation, task } = watch
    const titles = url.includes('/youre-hired/') ? { title_vi: title } : { title_en: title }
    const row = item('watch', watch, i, titles, { url, kind, source, access, situation })
    row.exercise('speaking', task)
  })
  appendPractice(item)
  // Break references to the offline catalog. Mutating a local QA fixture must
  // not affect another invocation in the same process.
  const result = structuredClone(manifest)
  validateManifest(result)
  return result
}

export function report(manifest) {
  const kinds = {}
  for (const { kind } of manifest.content_items) kinds[kind] = (kinds[kind] || 0) + 1
  return {
    kinds,
    rows: Object.fromEntries(Object.entries(manifest).map(([table, rows]) => [table, rows.length])),
    sha256: createHash('sha256').update(JSON.stringify(manifest)).digest('hex'),
  }
}
