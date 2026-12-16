import assert from 'node:assert/strict'
import test from 'node:test'
import { cefrLabel, ieltsReference, IELTS_CEFR_SOURCE } from '../src/cefrLabel.js'

test('only supported levels have a reference, without inventing an A2 band', () => {
  assert.equal(cefrLabel('A2'), 'A2 · IELTS —')
  assert.equal(cefrLabel('B1'), 'B1 · IELTS ≈4.0–5.0')
  assert.equal(cefrLabel('B2'), 'B2 · IELTS ≈5.5–6.5')
  for (const level of ['A1', 'C1', 'C2', 'A2–B1', 'B1–B2', 'Tự chọn', '']) {
    assert.equal(cefrLabel(level), level)
    assert.equal(ieltsReference(level), '')
  }
  assert.equal(new URL(IELTS_CEFR_SOURCE).origin, 'https://ielts.org')
})
