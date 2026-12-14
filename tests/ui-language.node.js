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
    ['Nội dung từ TiDB', 'Lessons from TiDB'],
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
