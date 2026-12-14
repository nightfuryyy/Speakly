import assert from 'node:assert/strict'
import test from 'node:test'
import worker from '../worker/catalog.js'
import { progressResponse } from '../worker/progress.js'
import { validProgress } from '../src/progress.js'

const endpoint = 'https://speakly.example.test/__speakly/progress'
const env = { TIDB_PROGRESS_DATABASE_URL: 'mysql://fixture.progress:dummy@mock.tidbcloud.com/private_db' }
const data = { 'speakly-stars': ['0-1'], 'speakly-rate': 1.25 }
const request = (body, headers = {}) => new Request(endpoint, {
  method: body ? 'PUT' : 'GET',
  headers: { 'x-speakly': 'progress', 'content-type': 'application/json', origin: new URL(endpoint).origin, ...headers },
  ...(body && { body: JSON.stringify(body) }),
})
const get = async id => (await progressResponse(request(), env, id)).json()
const put = (account, saved, update = data) => progressResponse(request({ ...saved, data: update }), env, account)

test('catalog and private DB are independent; no standalone identity, anonymous writes, cross-origin requests or root', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', () => { throw Error('unexpected SQL') })
  for (const unavailable of [{}, { TIDB_DATABASE_URL: env.TIDB_PROGRESS_DATABASE_URL },
    { ...env, TIDB_DATABASE_URL: env.TIDB_PROGRESS_DATABASE_URL },
    { ...env, TIDB_DATABASE_URL: env.TIDB_PROGRESS_DATABASE_URL.replace('fixture.progress', 'fixture.reader') },
    { ...env, TIDB_DATABASE_URL: env.TIDB_PROGRESS_DATABASE_URL.replace('private_db', 'catalog') },
    { TIDB_PROGRESS_DATABASE_URL: env.TIDB_PROGRESS_DATABASE_URL.replace('fixture.progress', 'fixture.root') },
    { TIDB_PROGRESS_DATABASE_URL: env.TIDB_PROGRESS_DATABASE_URL.replace('private_db', 'test') }]) {
    const res = await progressResponse(request(), unavailable, 'user')
    assert.deepEqual(await res.json(), { status: 'disabled' })
  }
  const fake = { 'oai-authenticated-user-id': 'spoofed' }
  const anonymous = await progressResponse(request(null, fake), env)
  assert.deepEqual(await anonymous.json(), { status: 'sign-in' })
  assert.equal((await progressResponse(request(data, fake), env)).status, 401)
  const standalone = await worker.fetch(request(null, fake), { ...env, ASSETS: { fetch: () => new Response('static') } })
  assert.equal(await standalone.text(), 'static')
  for (const headers of [{ origin: 'https://other.example.test' }, { 'sec-fetch-site': 'cross-site' }, { 'x-speakly': '' }])
    assert.equal((await progressResponse(request(data, headers), env, 'user')).status, 403)
  assert.equal(fetch.mock.callCount(), 0)
})

test('reject private input, invalid progress, oversized bodies, extra fields and alternate owner IDs before SQL', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', () => { throw Error() })
  const cursor = { scope: 'f'.repeat(64), revision: null }
  for (const illegal of [
    { 'speakly-interview-profile': { title: 'private' } }, { 'speakly-settings': { key: 'dummy' } },
    { 'speakly-flashcards': { cards: [], schedule: {} } }, { 'speakly-drills': ['item0-personal lesson title'] },
    { 'speakly-five-minute': { reviews: { 'private title': '2026-01-01' } } },
    { 'speakly-stars': ['99-99'] }, { 'speakly-stars': ['x'.repeat(100_000)] },
  ]) {
    assert.equal(validProgress(illegal), false)
    assert.equal((await put('user', cursor, illegal)).status, 400)
  }
  assert.equal((await put('user', { ...cursor, owner: 'other' })).status, 400)
  assert.equal((await put('user', cursor)).status, 409)
  assert.equal(fetch.mock.callCount(), 0)
})

// The real HTTP SDK formats every query. Only its fetch transport is replaced.
test('account isolation, first insert races, compare-and-swap and versioned updates through the HTTP driver', async t => {
  const rows = new Map()
  const rowset = body => Response.json(body, { headers: { 'TiDB-Session': 'fixture' } })
  t.mock.method(globalThis, 'fetch', async (target, init) => {
    assert.equal(new URL(target).protocol, 'https:')
    assert.equal(init.redirect, 'manual')
    assert.ok(init.signal)
    const { query } = JSON.parse(init.body)
    assert.doesNotMatch(query, /private-user-/)
    const owner = query.match(/'([0-9a-f]{64})'/)[1]
    const current = rows.get(owner)
    if (query.startsWith('SELECT ')) {
      assert.match(query, /WHERE owner_hash = '[0-9a-f]{64}' LIMIT 1$/)
      return rowset({ types: [{ name: 'revision', type: 'CHAR' }, { name: 'snapshot', type: 'JSON' }],
        rows: current ? [current] : [] })
    }
    const [revision, previous] = Array.from(query.matchAll(/'([0-9a-f-]{36})'/g), m => m[1])
    if (query.startsWith('INSERT IGNORE ')) {
      if (current) return rowset({ rowsAffected: '0' })
    } else {
      assert.match(query, /^UPDATE learner_progress SET .*WHERE owner_hash = .* AND revision = /)
      if (!current || current[0] !== previous) return rowset({ rowsAffected: 0 })
    }
    const snapshot = Buffer.from(query.match(/CONVERT\(0x([0-9a-f]+) USING utf8mb4\)/)[1], 'hex').toString()
    rows.set(owner, [revision, snapshot])
    return rowset({ rowsAffected: 1 })
  })
  const a = 'private-user-a', b = 'private-user-b'
  const initial = await get(a)
  assert.deepEqual(initial.data, null)
  const first = await put(a, initial)
  assert.match(first.headers.get('cache-control'), /no-store/)
  assert.equal(first.status, 200)
  assert.equal((await put(a, initial)).status, 409)
  assert.equal((await put(b, initial)).status, 409)
  assert.equal((await get(b)).data, null)
  const updated = await get(a)
  assert.deepEqual(updated.data, data)
  const next = { ...data, 'speakly-stars': ['0-3'] }
  assert.equal((await put(a, updated, next)).status, 200)
  assert.equal((await put(a, updated)).status, 409)
  assert.deepEqual((await get(a)).data, next)
  assert.equal(rows.size, 1)
})

test('upstream failures never leak the SQL, driver or credential through the response', async t => {
  t.mock.method(globalThis, 'fetch', () => { throw Error('dummy SQL provider failure') })
  const response = await progressResponse(request(), env, 'private-user')
  assert.equal(response.status, 502)
  assert.deepEqual(await response.json(), { error: 'unavailable' })
})
