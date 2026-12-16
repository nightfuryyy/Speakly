// node scripts/seed/index.js --apply --database NAME [--https]
import { buildManifest, report } from './manifest.js'
import { applyManifest, verifyManifest } from './database.js'
import { connectionOptions } from './connection.js'

const usage = 'npm run content:seed -- [--dry-run | --apply --database NAME [--https] | --verify --database NAME [--https]]'

async function run(args) {
  const [mode = '--dry-run', flag, name] = args
  const https = args.length === 4 && args[3] === '--https'
  if (mode === '--help' && args.length === 1) return console.log(usage)
  const dry = mode === '--dry-run' && args.length <= 1
  if (!dry && !(['--verify', '--apply'].includes(mode) && (args.length === 3 || https) && flag === '--database')) {
    throw new Error(usage)
  }
  const manifest = buildManifest()
  const summary = report(manifest)
  if (dry) return console.log(JSON.stringify({ mode: 'dry-run', ...summary }, null, 2))

  const raw = process.env.TIDB_SEED_DATABASE_URL
  const db = https
    ? (await import('./https.js')).connectHttpsSeed(raw, name)
    : await (await import('mysql2/promise')).createConnection(connectionOptions(raw, name))
  try {
    const [[row]] = await db.execute('SELECT DATABASE() AS db_name')
    if (row.db_name !== name) throw new Error('Unexpected database.')
    const sync = mode === '--verify' ? verifyManifest : applyManifest
    const result = await sync(db, manifest)
    console.log(JSON.stringify({ mode: mode.slice(2), ...summary, ...result }, null, 2))
  } finally {
    await db.end()
  }
}

run(process.argv.slice(2)).catch((err) => {
  // Do not print DSNs, database driver messages, raw SQL or source content.
  const message = err.message
  if (
    message === usage ||
    /^(Expected a matching|Unexpected database|Seed conflict|Missing seed|Invalid built-in|Commit not confirmed|Rollback not confirmed)/.test(
      message,
    )
  ) {
    console.error(message)
  } else {
    console.error(
      'Seed failed. Check local assets, the schema, transport and the permissions of the seed account.',
    )
  }
  process.exitCode = 1
})
