// Only shipped, distributable lessons enter this importer. No filesystem scan,
// app state, private shelf, recording, account, or uploaded pack is a source.
import teacher from '../../src/ipaTeacherData.js'
import words from '../../src/wordTrapData.js'
import vocabulary from '../../src/workVocabularyData.json' with { type: 'json' }
import drills from '../../src/soundDrills.json' with { type: 'json' }
import { splitExample } from '../../src/workVocabulary.js'

function guidance({ mouth, tongue, air, cue, mistake, bridge }) {
  return { mouth, tongue, air, cue, mistake, bridge }
}

function feedback({ trap, fix, note }) {
  return { trap, fix, ...(note !== undefined && { note }) }
}

export function appendPractice(item) {
  Object.entries(teacher).forEach(([sound, data], i) => {
    const { en, vi, word, phrase, phraseVi, sentence, sentenceVi } = data
    const row = item('ipa', { sound }, i, { title_en: en.name, title_vi: vi.name },
      { en: guidance(en), vi: guidance(vi) })
    row.segment(word, { ipa: sound })
    row.segment(phrase, { text_vi: phraseVi })
    row.segment(sentence, { text_vi: sentenceVi })
    row.exercise('self-check', en.check, vi.check)
  })
  words.forEach((data, i) => {
    const { en, vi, word, group, ipa, syllables, stress, source, workplace, phrase, sentence } = data
    const row = item('word', data, i, { title_en: word, title_vi: vi.meaning },
      { group, source, ...(workplace !== undefined && { workplace }) })
    row.segment(word, { ipa, text_vi: vi.meaning, metadata: { meaningEn: en.meaning, syllables, stress } })
    row.segment(phrase, { text_vi: vi.phrase })
    row.segment(sentence, { text_vi: vi.sentence })
    row.exercise('self-check', en.check, vi.check, { en: feedback(en), vi: feedback(vi) })
  })
  vocabulary.forEach((data, i) => {
    const { topic, term, meaningVi, example, exampleVi, noteEn, noteVi } = data
    const row = item('vocabulary', data, i, { title_en: term, title_vi: meaningVi }, { topic })
    row.segment(example, { text_vi: exampleVi, tip_vi: noteVi, metadata: { noteEn } })
    const split = splitExample(data)
    if (!split) throw Error('Invalid built-in cloze.')
    row.exercise('recall', split[0] + '____' + split[2], meaningVi)
  })
  for (const kind of ['stress', 'endings', 'linking']) {
    drills[kind].forEach((data, i) => {
      const { en, vi, word, phrase, source, answer, syllables, choices, tokens, distractor } = data
      const linking = kind === 'linking'
      const row = item(kind, data, i, { title_en: linking ? phrase : word }, { source })
      row.segment(phrase, linking
        ? { text_vi: vi.meaning, ipa: data.sound, metadata: { kind: data.kind, tokens } }
        : { ipa: data.ipa })
      row.exercise(kind, en.focus, vi.focus, {
        answer, explanationEn: en.explanation, explanationVi: vi.explanation,
        ...(linking ? { distractor, drillEn: en.drill, drillVi: vi.drill }
          : kind === 'stress' ? { syllables } : { choices }),
      })
    })
  }
}
