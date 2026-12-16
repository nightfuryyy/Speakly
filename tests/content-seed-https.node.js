import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { applyManifest, verifyManifest } from '../scripts/seed/database.js'
import { buildManifest, report } from '../scripts/seed/manifest.js'
import { connectHttpsSeed } from '../scripts/seed/https.js'

const { DatabaseSync } = await import('node:sqlite').catch(error => {
  if (error.code === 'ERR_UNKNOWN_BUILTIN_MODULE') return {}
  throw error
})
const needsSqlite = { skip: DatabaseSync ? false : 'Run Node with --experimental-sqlite for the SQL fixture' }

const database = 'speakly_catalog'
const raw = 'mysql://fixture.writer:only%40fixture@mock.tidbcloud.com:4000/' + database
const schema = readFileSync(new URL('../db/migrations/001_content.sql', import.meta.url), 'utf8')
  .replace(/INT UNSIGNED/g, 'INTEGER')
  .replace(/ENUM\(.+?\)/g, 'TEXT')
  .replace(/ ON UPDATE CURRENT_TIMESTAMP/g, '')
  .replace(/^\s+KEY .+$/gm, '')
  .replace(/UNIQUE KEY uq_item_kind_slug/g, 'UNIQUE')
  .replace(/ ENGINE=.+;/g, ';')
const sqliteSyntax = query => query.replace(/CONVERT\((?:0x([0-9a-f]+)|(X'')) USING utf8mb4\)/g,
  (_, hex) => "CAST(X'" + (hex || '') + "' AS TEXT)")

function fixture(t) {
  const sqlite = new DatabaseSync(':memory:')
  sqlite.exec('PRAGMA foreign_keys=ON;' + schema)
  t.after(() => sqlite.close())
  let session
  let turn = 0
  const calls = []
  const ok = (list = []) => {
    const types = Object.keys(list[0] ?? {}).map(name => ({
      name, type: name === 'metadata' ? 'JSON' : list.some(row => typeof row[name] === 'number') ? 'UNSIGNED INT' : 'VARCHAR',
    }))
    return Response.json({
      types, rows: list.map(row => types.map(({ name }) => row[name] === null ? null : String(row[name]))),
    }, { headers: { 'TiDB-Session': session ?? 'stateless-ok' } })
  }
  const db = connectHttpsSeed(raw, database, { transport: async (url, init) => {
    assert.equal(url, 'https://http-mock.tidbcloud.com/v1beta/sql')
    assert.equal(init.redirect, 'error')
    assert.ok(init.signal)
    const query = JSON.parse(init.body).query
    assert.equal(init.headers['TiDB-Database'], database)
    assert.equal(init.headers.Authorization, 'Basic ' + btoa('fixture.writer:only@fixture'))
    calls.push(query)
    const f = flags
    const prev = init.headers['TiDB-Session']
    if (query === 'BEGIN') {
      assert.equal(init.headers['TiDB-Isolation-Level'], 'REPEATABLE READ')
      assert.equal(prev, '')
      assert.equal(session, undefined)
      sqlite.exec('BEGIN')
      session = 'transaction-' + turn++
      return ok()
    }
    if (query === 'COMMIT' || query === 'ROLLBACK') {
      if (!session && query === 'ROLLBACK') return Response.json({}, { status: 409 })
      assert.equal(prev, session)
      sqlite.exec(query)
      session = undefined
      if (query === 'COMMIT' && f.lostCommitResponse) throw Error('dropped response')
      return ok()
    }
    assert.equal(prev, session ?? '')
    if (session) session = 'transaction-' + turn++
    if (query.startsWith('INSERT')) {
      assert.ok(session && query.startsWith('INSERT INTO '))
      if (f.breakAfter !== undefined && query.startsWith('INSERT INTO ' + f.breakAfter)) {
        session = prev
        return Response.json({}, { status: 409 })
      }
      sqlite.prepare(sqliteSyntax(query)).run()
      return ok()
    }
    assert.match(query, /^SELECT /)
    if (query === 'SELECT DATABASE() AS db_name') return ok([{ db_name: database }])
    return ok(sqlite.prepare(sqliteSyntax(query)).all())
  }})
  const flags = {}
  return { db, sqlite, calls, flags }
}

test('official SDK executes validated seed and read-back, second apply adds zero', needsSqlite, async t => {
  const { db, sqlite, calls } = fixture(t)
  const manifest = buildManifest()
  const expected = report(manifest).rows
  const preflight = await db.execute('SELECT DATABASE() AS db_name')
  assert.deepEqual(preflight, [[{ db_name: database }]])
  const probe = "Cách đọc: dừng, nói \"Keep 'going'… \\? 🎙️\"; không tách câu."
  assert.deepEqual(await db.execute('SELECT ? AS note, ? AS blank', [probe, '']), [[{ note: probe, blank: '' }]])
  assert.match(calls.at(-1), /^SELECT CONVERT\(0x[0-9a-f]+ USING utf8mb4\)/)
  assert.ok(!calls.at(-1).includes(probe))
  assert.deepEqual(await applyManifest(db, manifest), { inserted: expected, verified: expected })
  let stage = calls.length
  assert.deepEqual(await verifyManifest(db, manifest), { verified: expected })
  assert.ok(calls.slice(stage).every(q => q.startsWith('SELECT ')))
  stage = calls.length
  const replay = await applyManifest(db, manifest)
  assert.ok(Object.values(replay.inserted).every(n => n === 0))
  assert.ok(calls.slice(stage).every(q => !q.startsWith('INSERT')))
  assert.equal(sqlite.prepare('SELECT COUNT(*) AS n FROM content_items').get().n, expected.content_items)
  assert.equal(calls.filter(q => q === 'COMMIT').length, 2)
  assert.equal(calls.filter(q => q === 'ROLLBACK').length, 0)
  await db.end()
})

test('late failure rolls back earlier writes and changed rows do not overwrite existing rows', needsSqlite, async t => {
  const { db, sqlite, calls, flags } = fixture(t)
  const manifest = buildManifest()
  flags.breakAfter = 'content_exercises'
  await assert.rejects(applyManifest(db, manifest), /TiDB HTTPS request failed/)
  assert.equal(calls.at(-1), 'ROLLBACK')
  assert.equal(sqlite.prepare('SELECT COUNT(*) AS n FROM content_items').get().n, 0)
  assert.equal(sqlite.prepare('SELECT COUNT(*) AS n FROM content_segments').get().n, 0)
  flags.breakAfter = undefined
  await applyManifest(db, manifest)
  const modified = structuredClone(manifest)
  modified.content_segments[0].text_vi += ' Kho mới.'
  await assert.rejects(applyManifest(db, modified), /Seed conflict in content_segments/)
  assert.equal(calls.at(-1), 'ROLLBACK')
  assert.deepEqual(await verifyManifest(db, manifest), { verified: report(manifest).rows })
  await db.end()
})

test('lost commit acknowledgement demands independent read-back instead of replay', needsSqlite, async t => {
  const { db, flags, calls } = fixture(t)
  const manifest = buildManifest()
  flags.lostCommitResponse = true
  await assert.rejects(applyManifest(db, manifest), /Commit not confirmed.*--verify.*--https/)
  assert.equal(calls.filter(q => q === 'COMMIT').length, 1)
  const recent = calls.length
  assert.deepEqual(await verifyManifest(db, manifest), { verified: report(manifest).rows })
  assert.ok(calls.slice(recent).every(q => q.startsWith('SELECT ')))
  await db.end()
})

test('preflight rejects wrong database, DDL, root account and extra parameters without sending SQL', async () => {
  const calls = []
  const db = connectHttpsSeed(raw, database, { transport: async url => {
    calls.push(url)
    throw Error('Unexpected SQL')
  } })
  assert.throws(() => connectHttpsSeed(raw, 'wrong'), /non-root/)
  assert.throws(() => connectHttpsSeed(raw.replace(/writer/, 'root'), database), /non-root/)
  await assert.rejects(db.execute('CREATE TABLE temp (id INT)'), /statement is not allowed/)
  await assert.rejects(db.execute('INSERT INTO content_items (id) VALUES (?)', ['late']), /not allowed/)
  await assert.rejects(db.execute('SELECT ?', ['ok', 'bad']), /parameter count/)
  assert.equal(calls.length, 0)
})

test('HTTPS endpoint handles case-insensitive TiDB host names', async () => {
  const db = connectHttpsSeed(raw.replace('mock.tidbcloud.com', 'MOCK.TiDBCloud.com'), database, {
    transport: async url => {
      assert.equal(url, 'https://http-mock.tidbcloud.com/v1beta/sql')
      return Response.json({ types: [{ name: 'ping', type: 'VARCHAR' }], rows: [['ok']] }, { headers: { 'TiDB-Session': 'fixture' } })
    },
  })
  assert.deepEqual(await db.execute('SELECT 1 AS ping'), [[{ ping: 'ok' }]])
})
