import assert from 'node:assert/strict'
import test from 'node:test'
import { topics } from '../src/lessons.js'
import { passages, readingCheck } from '../src/passages.js'
import { starterExamples, studyLessons, studySupport } from '../src/studyLessons.js'
import { situations } from '../src/situations.js'
import { sentenceIndex } from '../src/content.js'
import { topicAudio } from '../src/topicAudio.js'
import { isValidGroup } from '../src/backup.js'
import { validProgress } from '../src/progress.js'
import { uiText } from '../src/uiLanguage.js'

test('new topics append to stable slots with dialogue hints, card variations and transfer tasks', () => {
  const sentences = sentenceIndex(topics)
  assert.equal(sentences['0-0'].english, 'Could I get an iced latte, please?')
  assert.equal(sentences['13-7'].english, 'I can look into a few options tonight.')
  assert.equal(sentences['14-0'].english, "I'd like some mangoes, please.")
  assert.equal(sentences['21-7'].english, "I'll share the results by Thursday afternoon.")
  assert.equal(topicAudio('0-0', sentences['0-0'].english), '/audio/0-0.mp3')
  assert.equal(new Set(starterExamples.map(([i, j]) => i + '-' + j)).size, starterExamples.length)
  for (let slot = 14; slot < 22; slot++) {
    const topic = topics[slot]
    assert.equal(topic.lines.length, 8)
    assert.equal(topic.questions.length, 6)
    const cards = starterExamples.filter(([i]) => i === slot)
    assert.equal(cards.length, 2)
    for (const [, line, sample] of cards) assert.notEqual(sample, topic.lines[line][0])
    for (const [i, [en]] of topic.lines.entries()) assert.equal(topicAudio(slot + '-' + i, en), null)
    for (const [i, { en, hint }] of topic.questions.entries()) {
      assert.ok(topic.lines[hint]?.[0])
      assert.equal(topicAudio(slot + '-q' + i, en), null)
    }
    const scene = situations.find(s => s.title === topic.name)
    assert.ok(scene.answer.startsWith(scene.starter))
    assert.ok(topic.lines.some(([en]) => en === scene.phrase))
    assert.notEqual(scene.recall, scene.question)
  }
  assert.ok(validProgress({ 'speakly-stars': ['0-0', '13-7', '14-0', '21-7'] }))
})

test('graded lessons stay filterable and only their original content receives study aids', () => {
  for (const level of ['A1', 'A2', 'B1', 'B2']) {
    assert.ok(isValidGroup('speakly-library-filters', { level }))
    assert.ok(studyLessons.filter(item => item.level === level).length >= 4)
  }
  for (const [slot, lesson] of studyLessons.entries()) {
    const support = studySupport(lesson, slot)
    assert.ok(support.question && support.text && support.starter)
    assert.ok(!lesson.audio)
    assert.equal(studySupport({ ...lesson, question: 'Another question?' }, slot), null)
    assert.equal(studySupport({ ...lesson, text: 'A different example.' }, slot), null)
    for (const text of [lesson.title, lesson.tip]) assert.notEqual(uiText('en', text), text)
    if (slot >= 8) assert.ok(lesson.text.toLowerCase().includes(lesson.phrase.toLowerCase()))
  }
  assert.ok(validProgress({ 'speakly-drills': studyLessons.map(({ id }) => id) }))
})

test('every reading check teaches a phrase from the exact passage and hides on other texts', () => {
  for (const [slot, article] of passages.entries()) {
    if (slot >= 4) assert.equal(article.deviceVoiceOnly, true)
    const check = readingCheck(article, slot)
    assert.ok(check.question && check.answer && check.phrase && check.meaning && check.task)
    assert.ok(article.lines.join(' ').toLowerCase().includes(check.phrase.toLowerCase()))
    assert.equal(readingCheck({ ...article, lines: ['Changed.'] }, slot), null)
    assert.equal(readingCheck(article, -1), null)
    for (const text of [article.title, article.tip, check.task]) assert.notEqual(uiText('en', text), text)
  }
})
