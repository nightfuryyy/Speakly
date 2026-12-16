import { isDeepStrictEqual } from 'node:util'
import { validateManifest } from './validate.js'

// All SQL names are hardcoded. Values, including Unicode and JSON, are bound
// by the selected driver. No concatenation of input identifiers or credentials.
const schema = {
  content_items: [
    'id',
    'kind',
    'slug',
    'parent_id',
    'title_en',
    'title_vi',
    'level',
    'sort_order',
    'status',
    'version',
    'metadata',
  ],
  content_segments: [
    'content_id',
    'position',
    'text_en',
    'text_vi',
    'speaker',
    'ipa',
    'tip_vi',
    'start_ms',
    'end_ms',
    'metadata',
  ],
  content_exercises: ['content_id', 'position', 'kind', 'prompt_en', 'prompt_vi', 'metadata'],
  media_assets: ['id', 'kind', 'url', 'mime_type', 'duration_ms', 'metadata'],
  content_media: ['content_id', 'role', 'position', 'asset_id'],
}
const columns = (table) => schema[table].map((c) => '`' + c + '`').join(',')
const placeholders = (row) => '(' + row.map(() => '?').join(',') + ')'
const key = (r) => JSON.stringify([r.id ?? r.content_id, r.role, r.position])
const batchSize = 50

async function missingRows(db, table, expected, ids) {
  const remaining = new Map(expected.map((row) => [key(row), row]))
  for (let i = 0; i < ids.length; i += batchSize) {
    const batch = ids.slice(i, i + batchSize)
    const [rows] = await db.execute(
      `SELECT ${columns(table)} FROM ${table} WHERE ${schema[table][0]} IN ${placeholders(batch)}`,
      batch,
    )
    for (const row of rows) {
      if (typeof row.metadata === 'string') row.metadata = JSON.parse(row.metadata)
      const id = key(row)
      if (!isDeepStrictEqual({ ...row }, remaining.get(id))) {
        throw new Error('Seed conflict in ' + table + '; no rows overwritten.')
      }
      remaining.delete(id)
    }
  }
  return Array.from(remaining.values())
}

async function insertRows(db, table, rows) {
  const unit = placeholders(schema[table])
  for (let i = 0; i < rows.length; i += batchSize) {
    const batch = rows.slice(i, i + batchSize)
    const values = batch.flatMap((row) =>
      schema[table].map((c) => (c === 'metadata' ? JSON.stringify(row[c]) : row[c])),
    )
    await db.execute(
      'INSERT INTO ' + table + ' (' + columns(table) + ') VALUES ' + batch.map(() => unit).join(','),
      values,
    )
  }
}

async function sync(db, manifest, write) {
  const counts = {}
  for (const table of Object.keys(schema)) {
    const ids = (table === 'media_assets' ? manifest.media_assets : manifest.content_items).map(
      (r) => r.id,
    )
    const missing = await missingRows(db, table, manifest[table], ids)
    if (!write && missing.length) throw new Error('Missing seed records in ' + table + '.')
    if (write) {
      if (table === 'content_items') {
        // Insert parent topics and films first, including on FK-enforcing TiDB.
        await insertRows(
          db,
          table,
          missing.filter((r) => !r.parent_id),
        )
        await insertRows(
          db,
          table,
          missing.filter((r) => r.parent_id),
        )
      } else await insertRows(db, table, missing)
    }
    counts[table] = write ? missing.length : manifest[table].length
  }
  return counts
}

// Requires a dedicated connection, not a pool. A replay inserts only missing
// rows. Any existing difference aborts the entire transaction for review.
export async function applyManifest(db, manifest) {
  validateManifest(manifest)
  await db.beginTransaction()
  try {
    const inserted = await sync(db, manifest, true)
    const verified = await sync(db, manifest, false)
    await db.commit()
    return { inserted, verified }
  } catch (err) {
    try {
      await db.rollback()
    } catch {
      if (!err.message?.startsWith('Commit not confirmed'))
        throw Error('Rollback not confirmed. Check database state before retrying.')
    }
    throw err
  }
}

export async function verifyManifest(db, manifest) {
  validateManifest(manifest)
  return { verified: await sync(db, manifest, false) }
}
