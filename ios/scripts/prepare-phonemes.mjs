// Build the same pinned scorer as the web app. No npm lifecycle scripts or runtime downloads.
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, writeFileSync, mkdtempSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
import { revision, modelAssets } from '../../src/pronunciation-assets.js'
const root = fileURLToPath(new URL('../../', import.meta.url))
const folder = resolve(root, 'ios/Generated/Phonemes')
const cache = process.env.SPEAKLY_MODEL_CACHE || mkdtempSync(join(tmpdir(), 'speakly-scorer-'))
mkdirSync(folder, { recursive: true })
const read = file => readFileSync(resolve(root, file), 'utf8')
const put = (name, contents) => writeFileSync(join(folder, name), contents)
function get(file, url, alg, hash, encoding = 'hex') {
  const path = join(cache, file)
  if (!existsSync(path)) execFileSync('curl', ['-fsSL','--proto','=https','--proto-redir','=https','--retry','3','--max-time','240','-o',path,url])
  const bytes = readFileSync(path)
  assert.equal(createHash(alg).update(bytes).digest(encoding), hash)
  return bytes
}
const pkg = JSON.parse(read('package-lock.json')).packages['node_modules/pronunciada']
assert.equal(pkg.version, '1.3.1')
get('engine.tgz', pkg.resolved, 'sha512', pkg.integrity.slice(7), 'base64')
const unpack = name => execFileSync('tar', ['-xOzf', join(cache, 'engine.tgz'), 'package/' + name], { maxBuffer: 16000000 })
const targets = JSON.parse(read('src/pronunciation-targets.json'))
const rows = JSON.parse(read('ios/Generated/Learning/library.json')).decks.flatMap(d => d.cards).filter(c => c.targetSounds)
assert.equal(rows.length, 71)
for (const {text} of rows) assert.ok(targets[text])
// A file-only page cannot fetch. Supply modules and byte arrays up front.
// Removal of ESM imports allows loading in a sandboxed file origin on WebKit.
const glue = unpack('pronunciada-module.mjs').toString().replaceAll('import.meta.url','location.href').replace('export default createPronunciadaModule;', '')
const wrapper = unpack('index.mjs').toString().replace(/^import .*$/m,'').replaceAll('export ', '')
  .replace('createPronunciadaModule(locateFile ? { locateFile } : {})','createPronunciadaModule({wasmBinary: assets.wasm, print:()=>{}, printErr:()=>{}})')
assert.ok(wrapper.includes('wasmBinary: assets.wasm'))
const quality = read('src/pronunciation-quality.js').replaceAll('export ', '')
put('engine.js', [glue,wrapper,quality,'const targets = '+JSON.stringify(targets),read('ios/scripts/score-local.js')].join('\n'))
put('notice.txt', [unpack('LICENSE'),unpack('NOTICE'),read('public/pronunciation-licenses.txt'),
  'Speakly iOS: adapted Pronunciada 1.3.1 module loading for offline WebKit, with preloaded verified assets.'].join('\n'))
const binary = {wasm: unpack('pronunciada-module.wasm')}
for (const [name, {sha,size}] of Object.entries(modelAssets)) {
  const bytes = get(name,'https://huggingface.co/spaces/kimitonatsu/pronunciada/resolve/'+revision+'/models/'+name,'sha256',sha)
  assert.equal(bytes.length, size)
  binary[name === 'model.onnx' ? 'model' : 'bundle'] = bytes
}
const scripts = ['engine.js']
for (const [key,bytes] of Object.entries(binary)) {
  const file = key+'.js'
  put(file, 'assets.'+key+' = decodeBytes("'+bytes.toString('base64')+'");')
  scripts.push(file)
}
put('index.html', `<!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self' file: 'wasm-unsafe-eval'; connect-src 'none'; base-uri 'none'; form-action 'none'">` +
  scripts.map(s=>'<script src="'+s+'"></script>').join(''))
console.log('Pronunciada 1.3.1 · pinned offline model, English bundle and 71 targets')
