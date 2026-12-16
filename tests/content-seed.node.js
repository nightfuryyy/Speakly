// npm run test:seed — no credentials, database server or network required.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { buildManifest, report } from '../scripts/seed/manifest.js'
import { validateManifest } from '../scripts/seed/validate.js'
import { connectionOptions } from '../scripts/seed/connection.js'
import { applyManifest, verifyManifest } from '../scripts/seed/database.js'
import { toExercise } from '../src/contentAdapter.js'
import { validExercise } from '../src/contentContract.js'
import { builtinId } from '../src/builtinIds.js'
import teacher from '../src/ipaTeacherData.js'
import words from '../src/wordTrapData.js'
import { topics } from '../src/lessons.js'
import { interviewTracks } from '../src/interviewBank.js'
import { situations } from '../src/situations.js'
import { passages } from '../src/passages.js'
import { studyLessons, starterExamples, roleplayPresets } from '../src/studyLessons.js'
import { watchSources } from '../src/watchSources.js'

const load = (name) => JSON.parse(readFileSync(new URL('../src/' + name + '.json', import.meta.url)))
const sources = {
  topic: topics,
  film: [...load('films'), ...load('modernFilms')],
  dialogue: load('dialogues'),
  song: load('songs'),
  passage: passages,
  interview: interviewTracks,
  lesson: studyLessons,
  situation: situations,
  watch: watchSources,
  ipa: Object.entries(teacher).map(([sound, data]) => ({ sound, ...data })),
  word: words,
  vocabulary: load('workVocabularyData'),
  ...load('soundDrills'),
}
const manifest = buildManifest()
const counts = {
  content_items: 357,
  content_segments: 938,
  content_exercises: 463,
  media_assets: 338,
  content_media: 398,
}

function joined(item) {
  const related = (r) => r.content_id === item.id
  return {
    ...item,
    segments: manifest.content_segments.filter(related),
    exercises: manifest.content_exercises.filter(related),
    media: manifest.content_media.filter(related).map((link) => ({
      ...link,
      ...manifest.media_assets.find((asset) => asset.id === link.asset_id),
    })),
  }
}

for (const [kind, originals] of Object.entries(sources)) {
  test(kind + ': every row round-trips with its local order, IDs and original data', () => {
    const rows = manifest.content_items.filter((item) => item.kind === kind)
    assert.equal(rows.length, originals.length)
    rows.forEach((row, i) => {
      assert.equal(row.id, builtinId(kind, originals[i], i))
      assert.equal(row.metadata.legacyIndex, i)
      assert.equal(row.sort_order, i)
      const result = toExercise(joined(row))
      if (kind === 'dialogue') {
        const { film, ...fields } = originals[i]
        assert.deepEqual(result, { filmId: builtinId('film', sources.film[film], film), ...fields })
      } else assert.deepEqual(result, originals[i])
      assert.equal(validExercise(kind, result), true, row.id)
    })
  })
}

test('new practice IDs are independent of sort order; nested metadata stays server-side', () => {
  assert.equal(builtinId('ipa', { sound: 'ɪ' }, 20), 'ipa:u-26a')
  assert.equal(builtinId('word', { word: 'Wednesday' }, 18), 'word:wednesday')
  const row = structuredClone(joined(manifest.content_items.find(r => r.kind === 'word')))
  row.metadata.privateNote = row.exercises[0].metadata.vi.privateNote = 'not-for-the-browser'
  assert.deepEqual(toExercise(row), words[0])
  row.exercises[0].metadata.vi.note = { private: 'not-for-the-browser' }
  assert.throws(() => toExercise(row))
})

test('public starter prompts retain local progress keys and original examples', () => {
  const cards = manifest.content_exercises.filter((row) => row.kind === 'flashcard')
  assert.deepEqual(
    cards.map((q) => [q.metadata.id, q.prompt_en]),
    starterExamples.map(([i, j, text]) => ['starter-' + i + '-' + j, text]),
  )
})

test('preset roleplays retain their 15 questions without importing custom sessions', () => {
  const presets = manifest.content_items
    .filter((item) => item.metadata.roleplayPreset)
    .map((item) => ({
      ...item.metadata.roleplayPreset,
      prompts: joined(item)
        .exercises.filter((q) => q.kind === 'scenario')
        .map((q) => q.prompt_en),
    }))
  assert.deepEqual(presets, roleplayPresets)
  assert.deepEqual(
    presets.map((p) => p.id),
    ['cafe', 'travel', 'work'],
  )
})

test('all shipped audio is referenced, never embedded; watch links do not import any media', () => {
  assert.deepEqual(report(manifest).rows, counts)
  const ids = new Set(manifest.content_media.map((link) => link.asset_id))
  assert.equal(ids.size, counts.media_assets)
  for (const { id, url } of manifest.media_assets) {
    assert.ok(ids.has(id))
    assert.match(url, /^\/audio\//)
  }
  assert.ok(!manifest.content_media.some((link) => link.content_id.startsWith('watch:')))
  assert.doesNotMatch(
    JSON.stringify(manifest),
    /data:audio|base64,|private-media|drive\.google\.com|blob:/,
  )
})

test('validation fails before SQL for reordered, orphaned, malformed, private or uncredited inputs', async () => {
  for (const mutate of [
    (m) => m.content_items[1].sort_order++,
    (m) => (m.content_items[1].id = m.content_items[0].id),
    (m) => (m.content_items[1].version = 0),
    (m) => (m.content_items[1].title_vi = 'x'.repeat(256)),
    (m) => (m.content_items.find((r) => r.kind === 'film').metadata.license = ''),
    (m) => (m.content_items.find((r) => r.kind === 'dialogue').parent_id = 'film:none'),
    (m) => (m.content_segments[0].end_ms = 0),
    (m) => (m.content_exercises[0].metadata.hint = 99),
    (m) => (m.media_assets[0].url = '/audio/../../private-media/take.mp3'),
    (m) => (m.content_media[0].asset_id = 'other'),
    (m) => (m.content_segments.find(r => r.content_id.startsWith('ipa:')).ipa = 'z'),
    (m) => (m.content_items.find(r => r.kind === 'word').metadata.source = 'https://example.org/'),
    (m) => (m.content_segments.find(r => r.content_id.startsWith('vocabulary:')).text_en = 'No gap.'),
    (m) => (m.content_exercises.find(r => r.kind === 'stress').metadata.answer = -1),
    (m) => (m.content_exercises.find(r => r.content_id === 'stress:stress-answer').metadata.answer = 1),
    (m) => (m.content_segments.find(r => r.content_id === 'word:restaurant').metadata.stress = 1),
    (m) => (m.content_segments.find(r => r.content_id === 'word:restaurant').ipa = 'ɹɛs.tə.ɹɑnt'),
    (m) => (m.content_segments.find(r => r.content_id === 'word:restaurant').ipa = 'ˈɹɛs.ˈtə.ɹɑnt'),
    (m) => (m.content_exercises.find(r => r.kind === 'endings').metadata.choices = ['s', 's', 'z']),
    (m) => (m.content_exercises.find(r => r.kind === 'linking').metadata.distractor = 0),
    (m) => (m.content_exercises.find(r => r.kind === 'linking').metadata.drillEn = { private: true }),
  ]) {
    const bad = structuredClone(manifest)
    mutate(bad)
    assert.throws(() => validateManifest(bad), /Invalid built-in/)
    await assert.rejects(applyManifest(null, bad), /Invalid built-in/)
  }
})

test('apply binds batches, verifies before commit and rolls back on late failure', async () => {
  const inserted = {}
  let rolledBack = false
  const fake = {
    async beginTransaction() {},
    async commit() {
      assert.fail('must not commit a failed readback')
    },
    async rollback() {
      rolledBack = true
    },
    async execute(sql, args) {
      assert.equal(sql.split('?').length - 1, args.length)
      assert.ok(!sql.includes('Tại quán'))
      if (sql.startsWith('SELECT ')) {
        if (inserted.content_media) throw new Error('readback failure')
        return [[]]
      }
      const [, table] = /^INSERT INTO ([a-z_]+) /.exec(sql)
      const rows = sql.split(' VALUES ')[1].split('),(').length
      assert.ok(rows <= 50)
      inserted[table] = (inserted[table] ?? 0) + rows
      return [{}]
    },
  }
  await assert.rejects(applyManifest(fake, manifest), /readback failure/)
  assert.equal(rolledBack, true)
  assert.deepEqual(inserted, counts)
})

test('replay does not rewrite records, verify never writes, changed rows are conflicts', async () => {
  const results = []
  const fake = {
    async beginTransaction() {
      results.push('begin')
    },
    async commit() {
      results.push('commit')
    },
    async rollback() {
      results.push('rollback')
    },
    async execute(sql, args) {
      assert.match(sql, /^SELECT /)
      const table = / FROM ([a-z_]+) WHERE /.exec(sql)[1]
      const rows = manifest[table].filter((r) => args.includes(r.id ?? r.content_id))
      return [rows.map((r) => (r.metadata ? { ...r, metadata: JSON.stringify(r.metadata) } : r))]
    },
  }
  assert.deepEqual(await verifyManifest(fake, manifest), { verified: counts })
  const replay = await applyManifest(fake, manifest)
  assert.ok(Object.values(replay.inserted).every((n) => n === 0))
  const changed = structuredClone(manifest)
  changed.content_segments[0].text_en += '!'
  await assert.rejects(applyManifest(fake, changed), /Seed conflict/)
  assert.deepEqual(results, ['begin', 'commit', 'begin', 'rollback'])
})

test('only a separate non-root TLS seed URL matching an explicit database is accepted', () => {
  const url = 'mysql://prefix.writer:sample%40only@region.tidbcloud.com:4000/speakly_check'
  const options = (raw) => connectionOptions(raw, 'speakly_check')
  assert.equal(options(url).password, 'sample@only')
  assert.equal(options(url).ssl.rejectUnauthorized, true)
  assert.equal(options(url).ssl.verifyIdentity, true)
  assert.equal(options(url).multipleStatements, false)
  for (const raw of [
    undefined,
    url + '?ssl=false',
    url + '#option',
    url.replace('writer', 'root'),
    url.replace('prefix.writer', '%72oot'),
    url.replace('4000', '3306'),
    url.replace('tidbcloud.com', 'tidbcloud.com.example.org'),
    url.replace('speakly_check', 'other'),
    url.replace('sample%40only', ''),
  ])
    assert.throws(() => options(raw), /non-root/)
})

test('default CLI validates without login; guards and errors never echo secrets', () => {
  const run = (...args) =>
    spawnSync(process.execPath, ['scripts/seed/index.js', ...args], {
      encoding: 'utf8',
      env: { TIDB_SEED_DATABASE_URL: 'bad-uri-must-not-be-printed' },
    })
  for (const args of [[], ['--dry-run']]) {
    const result = run(...args)
    assert.equal(result.status, 0)
    assert.deepEqual(JSON.parse(result.stdout), { mode: 'dry-run', ...report(manifest) })
  }
  for (const args of [
    ['--apply'],
    ['--apply', '--database', 'speakly'],
    ['--verify', '--database', 'other'],
  ]) {
    const result = run(...args)
    assert.equal(result.status, 1)
    assert.doesNotMatch(result.stdout + result.stderr, /must-not-be-printed/)
  }
})
