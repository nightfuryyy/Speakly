import { connect } from '@tidbcloud/serverless'
import { connectionOptions } from './connection.js'

const maxBytes = 2 * 1024 * 1024
const encoder = new TextEncoder()

// The driver substitutes positional parameters client-side. Send strings as
// UTF-8 hex, not quoted SQL, so a different sql_mode cannot change escaping.
function prepare(sql, values) {
  const params = []
  let i = 0
  const query = sql.replace(/\?/g, () => {
    const val = values[i++]
    if (typeof val === 'string') {
      if (!val) return "CONVERT(X'' USING utf8mb4)"
      params.push(encoder.encode(val))
      return 'CONVERT(? USING utf8mb4)'
    }
    if (val !== null && !Number.isSafeInteger(val)) throw Error('Invalid HTTPS seed parameter.')
    params.push(val)
    return '?'
  })
  if (i !== values.length) throw Error('Invalid HTTPS seed parameter count.')
  return [query, params]
}

async function limitedFetch(transport, endpoint, input, init) {
  if (input !== endpoint || init.method !== 'POST' || typeof init.body !== 'string' ||
      Buffer.byteLength(init.body) > maxBytes) throw Error('Invalid TiDB HTTPS request.')
  const response = await transport(input, {
    ...init, redirect: 'error', signal: AbortSignal.timeout(12_000),
  })
  if (!response.ok || !response.body) {
    if (response.body) await response.body.cancel()
    throw Error('TiDB HTTPS request failed.')
  }
  const reader = response.body.getReader()
  const chunks = []
  let size = 0
  while (true) {
    const { value, done } = await reader.read()
    if (done) break
    size += value.byteLength
    if (size > maxBytes) {
      await reader.cancel()
      throw Error('TiDB HTTPS response too large.')
    }
    chunks.push(value)
  }
  return new Response(new Blob(chunks), { headers: response.headers })
}

// Expose mysql2's [rows] shape to the shared importer. Each seed transaction
// belongs to exactly one official SDK transaction, never to a stateless query.
export function connectHttpsSeed(raw, database, { transport = fetch } = {}) {
  const { host, user, password } = connectionOptions(raw, database)
  const endpoint = new URL('/v1beta/sql', 'https://http-' + host).href
  const conn = connect({
    host, username: user, password, database,
    fetch: (input, init) => limitedFetch(transport, endpoint, input, init),
  })
  let tx
  let busy = false
  async function serial(action) {
    if (busy) throw Error('Concurrent HTTPS seed query.')
    busy = true
    try {
      return await action()
    } finally {
      busy = false
    }
  }

  return {
    execute(sql, values = []) {
      return serial(async () => {
        if (!/^SELECT /.test(sql) && !(tx && /^INSERT INTO /.test(sql)))
          throw Error('HTTPS seed statement is not allowed.')
        const [query, params] = prepare(sql, values)
        // Fresh stateless handle for every preflight/read-only query; no old
        // transaction session is used for the independent verification run.
        const handle = tx ?? connect(conn.getConfig())
        return [await handle.execute(query, params)]
      })
    },
    beginTransaction() {
      return serial(async () => {
        if (tx) throw Error('HTTPS seed transaction already active.')
        tx = await conn.begin({ isolation: 'REPEATABLE READ' })
      })
    },
    commit() {
      return serial(async () => {
        if (!tx) throw Error('No HTTPS seed transaction.')
        try {
          await tx.commit()
          tx = undefined
        } catch {
          throw Error('Commit not confirmed. Run --verify with --https before any retry.')
        }
      })
    },
    rollback() {
      return serial(async () => {
        if (!tx) return
        try {
          await tx.rollback()
        } finally {
          tx = undefined
        }
      })
    },
    async end() { await this.rollback() },
  }
}
