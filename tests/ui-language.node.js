import assert from 'node:assert/strict'
import test from 'node:test'
import { UI_LANGUAGE_KEY, normalizeUiLanguage, readUiLanguage, uiText } from '../src/uiLanguage.js'

test('Vietnamese is the default and an English setting is restored', () => {
  assert.equal(readUiLanguage({ getItem: () => null }), 'vi')
  assert.equal(readUiLanguage({ getItem: key => key === UI_LANGUAGE_KEY ? 'en' : null }), 'en')
  assert.equal(readUiLanguage({ getItem: () => { throw new Error('blocked') } }), 'vi')
  assert.equal(normalizeUiLanguage('en-US'), 'vi')
})

test('representative navigation and action text switch without touching Vietnamese', () => {
  for (const [vi, en] of [
    ['Luyện nói', 'Speaking'],
    ['Hội thoại', 'Conversation'],
    ['Bài hát', 'Songs'],
    ['Bài học từ máy chủ Speakly', 'Lessons from the Speakly server'],
    ['Cài đặt AI', 'AI settings'],
  ]) {
    assert.equal(uiText('en', vi), en)
    assert.equal(uiText('vi', vi), vi)
  }
})

test('variables are formatted as text and missing dictionary entries remain as provided', () => {
  assert.equal(uiText('en', 'Nghe từ {word}', { word: 'bus' }), 'Listen to the word bus')
  assert.equal(uiText('vi', 'Nghe từ {word}', { word: 'bus' }), 'Nghe từ bus')
  assert.equal(uiText('en', 'Câu mẫu do người học nhập.'), 'Câu mẫu do người học nhập.')
  assert.equal(uiText('en', 'Tải thêm {kind}'), 'Load more {kind}')
  assert.equal(uiText('en', 'constructor'), 'constructor')
})

test('English controls interpolate review delays, song lines and destructive backup counts', () => {
  assert.equal(uiText('en', 'Hẹn ôn sau {count} ngày', { count: 7 }), 'Schedule review in 7 days')
  assert.equal(uiText('en', 'Dừng dòng {line}', { line: 3 }), 'Stop line 3')
  assert.match(uiText('en', 'Khôi phục sẽ thay thế {count} nhóm dữ liệu học hiện có trên trình duyệt này. Tiếp tục?', { count: 4 }), /replace 4 existing study data groups/)
})

test('English count forms distinguish a single day, card, clip or due item from zero and many', () => {
  for (const [phrase, one, other] of [
    ['{count} ngày', 'day', 'days'],
    ['{count} thẻ', 'card', 'cards'],
    ['{count} đoạn nghe chép', 'dictation clip', 'dictation clips'],
    ['{count} câu ôn', 'sentence to review', 'sentences to review'],
    ['{count} thẻ đến hạn', 'card due', 'cards due'],
  ]) {
    for (const count of [0, 1, 2, 11]) {
      assert.equal(uiText('en', phrase, { count }), count + ' ' + (count === 1 ? one : other))
      assert.equal(uiText('vi', phrase, { count }), phrase.replace('{count}', count))
    }
  }
  assert.equal(uiText('en', 'Ôn {count} câu đến hạn', { count: 1 }), 'Review 1 due sentence')
  assert.equal(uiText('en', 'Chuỗi {count} ngày', { count: 1 }), 'Streak: 1 day')
})

test('each built-in topic, speaking tip and interview option has an English rendering', async () => {
  const { topics } = await import('../src/lessons.js')
  const { interviewTracks, interviewLevels } = await import('../src/interviewBank.js')
  for (const vi of [
    ...topics.flatMap(topic => [topic.name, ...topic.lines.map(line => line[3])]),
    ...interviewLevels,
    ...interviewTracks.flatMap(track => [track.title, ...track.questions.map(question => question.tip)]),
  ]) {
    assert.notEqual(uiText('en', vi), vi, vi)
    assert.equal(uiText('vi', vi), vi)
  }
})

test('live transcription issues have English recovery instructions', () => {
  for (const phrase of [
    'Chế độ nhận diện trực tiếp chưa bắt được lời. Hãy thử nhận diện lại bản ghi.',
    'Chế độ nhận diện trực tiếp bị gián đoạn. Bạn có thể nhận diện lại bản ghi.',
  ]) assert.match(uiText('en', phrase), /^Live transcription.*transcrib.*recording/)
})
