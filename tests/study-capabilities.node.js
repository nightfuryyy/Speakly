import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'
import { sendStudyCapability, studyPackPath } from '../scripts/study-capabilities.mjs'

test('an authorized server advertises a readable file without returning its contents', () => {
  const cwd = process.cwd()
  const fixture = mkdtempSync(join(tmpdir(), 'speakly-capabilities-'))
  function response(overrides = {}, authorized = true) {
    const req = { url: '/speakly-capabilities.json', method: 'GET', headers: {
      'x-speakly': 'personal', 'sec-fetch-site': 'same-origin',
    }, ...overrides }
    const res = {
      writeHead(status, headers) {
        assert.equal(status, 200)
        assert.equal(headers['Cache-Control'], 'no-store')
      },
      end(body) { this.body = JSON.parse(body) },
    }
    assert.equal(sendStudyCapability(req, res, authorized), true)
    return res.body
  }
  try {
    process.chdir(fixture)
    assert.deepEqual(response(), { personalStudy: false })
    mkdirSync('scratch')
    mkdirSync(studyPackPath)
    assert.deepEqual(response(), { personalStudy: false })
    rmSync(studyPackPath, { recursive: true })
    writeFileSync(studyPackPath, 'synthetic private fixture')
    assert.deepEqual(response(), { personalStudy: true })
    assert.deepEqual(response({}, false), { personalStudy: false })
    assert.deepEqual(response({ method: 'POST' }), { personalStudy: false })
    assert.deepEqual(response({ headers: {} }), { personalStudy: false })
    assert.deepEqual(response({ headers: { 'x-speakly': 'personal', 'sec-fetch-site': 'cross-site' } }),
      { personalStudy: false })
    assert.equal(sendStudyCapability({ url: '/__speakly/study' }, {}, true), false)
  } finally {
    process.chdir(cwd)
    rmSync(fixture, { recursive: true, force: true })
  }
})
