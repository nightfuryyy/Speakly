import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const base = fileURLToPath(new URL('../Generated/Lesson/', import.meta.url))
const manifest = JSON.parse(readFileSync(join(base, 'content-manifest.json')))
const fixture = JSON.parse(readFileSync(new URL('../Fixtures/cafe-a1.json', import.meta.url)))
assert.equal(manifest.scope, 'subset')
assert.equal(manifest.id, 'topic:topic-0')
assert.equal(manifest.github, fixture.github)
assert.equal(manifest.siteReference, fixture.siteReference)
assert.deepEqual(manifest.lineIDs, fixture.lines.map(x => x[0]))
assert.deepEqual(manifest.counts, {topics: 1, lines: 8, mp3: 0})
const sortedPaths = ['content-manifest.json', 'lesson.json']
const actual = readdirSync(base, { recursive: true, withFileTypes: true })
  .filter(x => !x.isDirectory()).map(x => join(x.parentPath, x.name).slice(base.length)).sort()
assert.deepEqual(actual, sortedPaths, 'Package contains missing or unapproved files')
for (const file of manifest.files) {
  const input = readFileSync(join(base, file.path))
  assert.equal(file.bytes, input.length)
  assert.equal(file.sha256, createHash('sha256').update(input).digest('hex'))
}
const lesson = JSON.parse(readFileSync(join(base, 'lesson.json')))
assert.equal(lesson.id, fixture.id)
assert.equal(lesson.lines.length, 8)
for (const [i, line] of lesson.lines.entries()) {
  assert.equal(line.id, fixture.lines[i][0])
  assert.equal(line.audio, line.id)
  const row = [line.english, line.ipa, line.vietnamese, line.tipVI]
  assert.equal(createHash('sha256').update(JSON.stringify(row)).digest('hex'), fixture.lines[i][1])
}
console.log('Verified identity, mapping and allowlist for all eight prompts.')
