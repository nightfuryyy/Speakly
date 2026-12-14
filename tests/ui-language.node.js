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
