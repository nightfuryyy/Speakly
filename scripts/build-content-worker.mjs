import { build } from 'vite'
import { writeFile } from 'node:fs/promises'

// GitHub demo only; existing managed Sites keep their own manifest and AI Worker.
await build({ build: { outDir: 'dist/client' } })
await build({
  configFile: false,
  publicDir: false,
  ssr: { target: 'webworker', noExternal: ['@tidbcloud/serverless'] },
  build: {
    ssr: 'worker/catalog.js',
    outDir: 'dist/server',
    rollupOptions: { output: { entryFileNames: 'index.js' } },
  },
})
await writeFile('dist/server/wrangler.json', JSON.stringify({
  name: 'speakly-catalog',
  main: './index.js',
  compatibility_date: '2026-06-01',
  assets: { directory: '../client', binding: 'ASSETS', run_worker_first: true },
}, null, 2) + '\n')
