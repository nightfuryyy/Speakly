// npm run test:content. No real database or provider traffic.
import test from 'node:test'
import assert from 'node:assert/strict'
import { buildManifest } from '../scripts/seed/manifest.js'
import worker from '../worker/catalog.js'
import { readContentPage } from '../worker/content.js'
import { kinds } from '../src/contentContract.js'
import { mergePage, requestPage, resolveDialogues, sentenceIndex, sentenceKey } from '../src/content.js'
import { topics } from '../src/lessons.js'
import { isValidGroup } from '../src/backup.js'
import { topicAudio } from '../src/topicAudio.js'

const request = (query, options) => new Request('https://example.test/__speakly/content?' + query, options)
const config = db => ({ TIDB_DATABASE_URL: 'mysql://fixture.reader:dummy@mock.tidbcloud.com/' + db })

test('missing/unsafe bindings, unsupported kinds, writes and invalid cursors never reach TiDB', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', () => { throw Error() })
  for (const env of [{}, config('mysql'), config('test'), config('db?ssl=false'),
    { TIDB_DATABASE_URL: config('db').TIDB_DATABASE_URL.replace('reader', 'root') }]) {
    const res = await worker.fetch(request('kind=song'), env)
    assert.equal(res.status, 503)
    assert.deepEqual(await res.json(), { error: 'not_configured' })
  }
  for (const q of ['kind=unknown', 'kind=song&kind=film', 'kind=song&sql=select',
    'kind=song&after=1:film:x', 'kind=topic&after=2:topic:a%27', 'kind=topic&after=4294967296:topic:a'])
    assert.equal((await worker.fetch(request(q), config('db'))).status, 400)
  assert.equal((await worker.fetch(request('kind=song', { method: 'POST' }), config('db'))).status, 405)
  assert.equal(fetch.mock.callCount(), 0)
})

// Real serverless SDK; replace only its fetch transport. Exercise JSON decoding,
// the joins, public projection, cache, and the boundary between API and UI.
test('all published kinds across pages, changed text, cache isolation and TTL', async t => {
  const db = buildManifest()
  const lyric = 'Ngôi sao trong bản kiểm thử'
  const lesson = 'We review the work together.'
  db.content_segments.find(r => r.content_id === 'song:twinkle-star').text_vi = lyric
  db.content_segments.find(r => r.content_id === 'lesson:work0').text_en = lesson
  db.content_items[0].metadata.privateNote = 'not-for-the-browser'
  db.content_items.find(r => r.kind === 'ipa').metadata.en.privateNote = 'not-for-the-browser'
  db.content_exercises.find(r => r.kind === 'linking').metadata.answer = 100
  let kind
  let pages = 0
  const queries = []
  t.mock.method(globalThis, 'fetch', async (url, init) => {
    assert.equal(new URL(url).protocol, 'https:')
    assert.equal(init.redirect, 'manual')
    assert.ok(init.signal)
    const sql = JSON.parse(init.body).query
    assert.match(sql, /^SELECT /)
    assert.match(sql, /LIMIT \d+$/)
    queries.push(sql)
    const table = sql.match(/FROM (\w+)/)[1]
    const after = sql.match(/sort_order > (\d+).*id > '([^']+)'/)
    const list = db[table].filter(r => table === 'content_items'
      ? r.kind === kind && r.status === 'published' && (!after || r.sort_order > +after[1] ||
        (r.sort_order === +after[1] && r.id > after[2]))
      : sql.includes("'" + r.content_id + "'"))
      .slice(0, Number(sql.match(/LIMIT (\d+)$/)[1]))
      .map(r => r.asset_id ? { ...r, ...db.media_assets.find(a => a.id === r.asset_id) } : r)
    const types = Object.keys(list[0] || {}).map(name => ({
      name, type: name === 'metadata' ? 'JSON' : list.some(r => typeof r[name] === 'number') ? 'INT' : 'VARCHAR',
    }))
    const rows = list.map(r => types.map(({ name, type }) =>
      r[name] == null ? null : type === 'JSON' ? JSON.stringify(r[name]) : String(r[name])))
    return Response.json({ types, rows }, { headers: { 'TiDB-Session': 'fixture' } })
  })
  for (kind of kinds) {
    const ids = []
    let after = null
    let skipped = 0
    do {
      const query = 'kind=' + kind + (after ? '&after=' + encodeURIComponent(after) : '')
      const response = await worker.fetch(request(query), config('demo'))
      assert.equal(response.status, 200)
      const page = await response.json()
      assert.ok(page.items.length <= 24)
      skipped += page.skipped
      ids.push(...page.items.map(row => row.id))
      assert.doesNotMatch(JSON.stringify(page), /dummy|not-for-the-browser|data:audio|mysql:/)
      if (kind === 'song') assert.equal(page.items[0].exercise.lines[0].vi, lyric)
      if (kind === 'lesson') assert.equal(page.items[0].exercise.text, lesson)
      if (kind === 'topic') assert.equal(page.items[0].preset.prompts.length, 5)
      assert.deepEqual(await (await worker.fetch(request(query), config('demo'))).json(), page)
      after = page.next
      assert.ok(++pages <= 40)
    } while (after)
    assert.equal(skipped, kind === 'linking' ? 1 : 0)
    assert.deepEqual(ids, db.content_items.filter(r => r.kind === kind).slice(skipped).map(r => r.id))
  }
  assert.equal(queries.length, 4 * pages)
  assert.match(queries[0], /status = 'published'/)
  kind = 'topic'
  await worker.fetch(request('kind=topic'), config('other'))
  const later = Date.now() + 91_000
  t.mock.method(Date, 'now', () => later)
  await worker.fetch(request('kind=topic'), config('demo'))
  assert.equal(queries.length, 4 * pages + 8)
})

test('keysets use a deterministic tie break and bound scalar parameters, never offset', async () => {
  const rows = Array.from({ length: 25 }, (_, i) => ({
    id: 'topic:k' + (10 + i), kind: 'topic', slug: 'k' + (10 + i), sort_order: 1,
  }))
  const first = await readContentPage(async sql => sql.includes('FROM content_items') ? rows : [], 'topic')
  assert.equal(first.items.length, 24)
  assert.equal(first.next, '1:topic:k33')
  await readContentPage(async (sql, params) => {
    assert.match(sql, /sort_order = \? AND id > \?/)
    assert.doesNotMatch(sql, /OFFSET|k33/)
    assert.deepEqual(params, ['topic', 1, 1, 'topic:k33'])
    return []
  }, 'topic', first.next)
})

test('stable IDs keep existing schedule slots and reject malformed replacements', () => {
  const fresh = { ...topics[1], name: 'Mới' }
  const page = mergePage('topic', topics, { items: [
    { id: 'topic:another', exercise: fresh },
    { id: 'topic:topic-1', exercise: fresh },
    { id: 'topic:topic-0', exercise: { ...fresh, lines: [] } },
  ] })
  assert.equal(page.skipped, 1)
  assert.equal(page.content[0], topics[0])
  assert.equal(sentenceIndex(page.content)['1-0'].topic, 'Mới')
  const id = sentenceKey(page.content.at(-1), topics.length, 0)
  assert.equal(id, 'topic:another:0')
  assert.ok(isValidGroup('speakly-stars', ['0-0', id]))
  assert.equal(isValidGroup('speakly-stars', ['99-99']), false)
  assert.equal(topicAudio('0-0', 'A changed English sentence.'), null)
})

test('upstream failures do not expose errors or poison cache; static HTML is not a valid API', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', async () => { throw Error('dummy') })
  for (let i = 0; i < 2; i++) {
    const res = await worker.fetch(request('kind=lesson'), config('outage'))
    assert.equal(res.status, 502)
    assert.deepEqual(await res.json(), { error: 'unavailable' })
  }
  assert.equal(fetch.mock.callCount(), 2)
  fetch.mock.mockImplementation(async () => new Response('<html></html>'))
  await assert.rejects(requestPage('lesson'), /not_configured/)
})

test('legacy bookmarks survive same-length reorders and changed base English', () => {
  for (const lines of [
    topics[0].lines.toReversed(),
    topics[0].lines.map((line, i) => i ? line : ['Another sentence.', ...line.slice(1)]),
  ]) {
    const page = mergePage('topic', topics, { items: [
      { id: 'topic:topic-0', exercise: { ...topics[0], lines } },
    ] })
    assert.equal(page.skipped, 1)
    assert.equal(page.content[0], topics[0])
    assert.equal(sentenceIndex(page.content)['0-0'].english, topics[0].lines[0][0])
  }
})

test('film parent IDs survive page order; unresolved numeric slots never point at a remote film', () => {
  const offline = [{ title: 'A' }]
  const original = [{ film: 0 }]
  const rows = [...original, { filmId: 'film:other', film: 0 }, { film: 1 }]
  assert.deepEqual(resolveDialogues(offline, rows, offline, original), original)
  const films = [...offline, { catalogId: 'film:x' }, { catalogId: 'film:other' }]
  assert.deepEqual(resolveDialogues(films, rows, offline, original).map(d => d.film), [0, 2])
  assert.deepEqual(resolveDialogues(offline, [{ filmId: 'film:missing' }], offline, original), original)
})
