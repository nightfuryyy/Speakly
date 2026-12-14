// Build-time only. curl supports the system's proxy settings; credentials are not needed.
import { execFileSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createHash } from 'node:crypto'
import { revision, modelAssets, partSize, assetDirectory } from '../src/pronunciation-assets.js'

const output = new URL('../public/' + assetDirectory, import.meta.url)
const tmp = mkdtempSync(join(tmpdir(), 'speakly-model-'))
try {
  for (const [name, { sha, size, parts }] of Object.entries(modelAssets)) {
    const file = join(tmp, name)
    execFileSync('curl', ['--fail', '--location', '--retry', '2', '--max-time', '240', '--output', file,
      'https://huggingface.co/spaces/kimitonatsu/pronunciada/resolve/' + revision + '/models/' + name], { stdio: 'inherit' })
    const bytes = readFileSync(file)
    if (bytes.length !== size || createHash('sha256').update(bytes).digest('hex') !== sha) {
      throw new Error('Unexpected Pronunciada asset: ' + name)
    }
    mkdirSync(output, { recursive: true })
    for (let i = 0; i < parts; i++) writeFileSync(new URL(name + '.' + i, output), bytes.subarray(i * partSize, (i + 1) * partSize))
  }
} finally {
  rmSync(tmp, { recursive: true, force: true })
}
