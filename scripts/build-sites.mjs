import { build } from 'vite'
import { cp, mkdir, rm, writeFile, access } from 'node:fs/promises'
import { assetDirectory, modelAssets } from '../src/pronunciation-assets.js'

const chunks = Object.entries(modelAssets).flatMap(([name, asset]) =>
  Array.from({ length: asset.parts }, (_, index) => 'public/' + assetDirectory + name + '.' + index))
try { await Promise.all(chunks.map(file => access(file))) }
catch { await import('./prepare-pronunciation-assets.js') }

await rm('dist', { recursive: true, force: true })
await build({ build: { outDir: 'dist/client' } })
await build({
  configFile: false,
  publicDir: false,
  ssr: { target: 'webworker', noExternal: ['@tidbcloud/serverless'] },
  build: {
    ssr: 'worker/index.js',
    outDir: 'dist/server',
    rollupOptions: { output: { entryFileNames: 'index.js' } },
  },
})
// The public repository does not include a live Site's hosting manifest.
const manifest = '.openai/hosting.json'
if (await access(manifest).then(() => true, (error) => {
  if (error.code === 'ENOENT') return false
  throw error
})) {
  await mkdir('dist/.openai', { recursive: true })
  await cp(manifest, 'dist/.openai/hosting.json')
}
await writeFile('dist/server/wrangler.json', JSON.stringify({
  name: 'speakly-redesign',
  main: './index.js',
  compatibility_date: '2026-06-01',
  assets: { directory: '../client', binding: 'ASSETS', run_worker_first: true },
}, null, 2) + '\n')
