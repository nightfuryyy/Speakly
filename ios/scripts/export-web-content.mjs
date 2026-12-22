// Build only the reviewed eight-line subset. No environment, globbing or network.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { lstatSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { join, resolve } from 'node:path'
import { topics } from '../../src/lessons.js'
import { builtinId } from '../../src/builtinIds.js'

const root = fileURLToPath(new URL('../../', import.meta.url))
const read = path => {
  const file = join(root, path)
  assert.equal(realpathSync(file), resolve(file), 'Do not follow symlinks')
  assert.ok(lstatSync(file).isFile())
  return readFileSync(file)
}
const digest = data => createHash('sha256').update(data).digest('hex')
const json = data => Buffer.from(JSON.stringify(data, null, 2) + '\n')
const fixture = JSON.parse(read('ios/Fixtures/cafe-a1.json'))
const en = JSON.parse(read('src/lessons-en.json'))
const topic = topics[0]
const id = builtinId('topic', topic, 0)
assert.equal(id, fixture.id)
assert.equal(topic.name, fixture.titleVI)
assert.equal(topic.level, fixture.level)
assert.equal(en[topic.name], fixture.titleEN)
assert.equal(fixture.scope, 'subset')
assert.equal(fixture.lines.length, 8)
assert.equal(topic.lines.length, fixture.lines.length)
assert.equal(read('NOTICE').toString().trim(), fixture.notice)
assert.equal(digest(JSON.stringify(topic.lines.map(line => en[line[3]]))), fixture.translationDigest)
const files = new Map()
const lines = topic.lines.map((row, index) => {
  const [lineID, textHash] = fixture.lines[index]
  assert.equal(lineID, id + ':' + index)
  assert.equal(digest(JSON.stringify(row)), textHash, 'Unexpected lesson change at ' + index)
  const [english, ipa, vietnamese, tipVI] = row
  // No recorded samples: the app reads the sentence with an AI or device voice.
  return { id: lineID, english, ipa, vietnamese, tipVI, tipEN: en[tipVI], audio: lineID }
})
const { schema, scope, github, siteReference, omitted, titleVI, titleEN, level,
        notice, license } = fixture
files.set('lesson.json', json({ id, titleVI, titleEN, level, lines }))
const manifest = { schema, scope, github, siteReference, omitted, notice, license,
  counts: { topics: 1, lines: lines.length, mp3: 0 },
  id, lineIDs: lines.map(x => x.id),
  files: [...files].map(([path, bytes]) => ({path, bytes: bytes.length, sha256: digest(bytes)})) }
files.set('content-manifest.json', json(manifest))
const destination = join(root, 'ios/Generated/Lesson')
mkdirSync(destination, { recursive: true })
// Generated folders from earlier builds may still hold the retired clips.
rmSync(join(destination, 'audio'), { recursive: true, force: true })
for (const [path, bytes] of files) {
  const output = join(destination, path)
  assert.equal(realpathSync(resolve(output, '..')), resolve(output, '..'))
  writeFileSync(output + '.new', bytes, { flag: 'wx' })
  renameSync(output + '.new', output)
}
console.log('Speakly iOS subset', manifest.id, manifest.counts)
