import { test } from 'node:test'
import assert from 'node:assert/strict'
import { applyNewcomerPreview } from '../src/newcomerPreview.js'

test('local newcomer preview switches fixtures, preserves preview progress on reload, and restores the original data on exit', () => {
  const stats = '{"days":{"2026-03-01":4},"done":["0-0"]}'
  const data = new Map([['speakly-stats', stats], ['speakly-settings', 'untouched']])
  const storage = { getItem: key => data.get(key) ?? null, setItem: (key, value) => data.set(key, value), removeItem: key => data.delete(key) }
  applyNewcomerPreview(storage, '?preview=returning')
  assert.equal(JSON.parse(data.get('speakly-five-minute')).active.step, 2)
  data.set('speakly-stars', '["0-3"]')
  applyNewcomerPreview(storage, '?preview=returning')
  assert.equal(data.get('speakly-stars'), '["0-3"]')
  applyNewcomerPreview(storage, '?preview=new')
  assert.equal(data.has('speakly-stats'), false)
  assert.equal(data.has('speakly-five-minute'), false)
  applyNewcomerPreview(storage, '')
  assert.deepEqual([...data].sort(), [['speakly-settings', 'untouched'], ['speakly-stats', stats]])
})
