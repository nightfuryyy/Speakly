import { createScorer } from 'pronunciada'
import wasmUrl from 'pronunciada/pronunciada-module.wasm?url'
import { assetDirectory, modelAssets, partSize } from './pronunciation-assets.js'
import { summarizeAlignment } from './pronunciation-quality.js'

let scorer
async function asset(name) {
  const { size, parts, sha } = modelAssets[name]
  const base = new URL(import.meta.env.BASE_URL + assetDirectory, self.location.origin)
  const result = new Uint8Array(size)
  let cache
  try { cache = await caches.open('speakly-' + assetDirectory) } catch { /* private mode */ }
  const urls = Array.from({ length: parts }, (_, i) => new URL(name + '.' + i, base).href)
  async function assemble(useCache) {
    for (let i = 0; i < parts; i++) {
      const options = { credentials: 'omit', redirect: 'error', method: 'GET' }
      const response = (useCache && await cache?.match(urls[i]).catch(() => null)) || await fetch(urls[i], options)
      if (!response.ok) throw new Error('Pronunciada asset unavailable')
      const bytes = new Uint8Array(await response.arrayBuffer())
      if (bytes.length !== Math.min(partSize, size - i * partSize)) throw new Error('Invalid asset size')
      result.set(bytes, i * partSize)
    }
    const digest = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', result)),
      x => x.toString(16).padStart(2, '0')).join('')
    if (digest !== sha) throw new Error('Invalid pronunciation asset checksum')
  }
  try { await assemble(true) } catch (error) {
    if (!cache) throw error
    const old = await Promise.all(urls.map(url => cache.match(url).catch(() => null)))
    if (!old.some(Boolean)) throw error
    await Promise.all(urls.map(url => cache.delete(url).catch(() => false)))
    await assemble(false)
  }
  if (cache) {
    for (let i = 0; i < parts; i++) {
      try {
        if (!(await cache.match(urls[i]))) {
          await cache.put(urls[i], new Response(result.slice(i * partSize, (i + 1) * partSize)))
        }
      } catch { /* scoring still works if storage quota is exhausted */ }
    }
  }
  return result
}

self.onmessage = async ({ data: { id, samples, target } }) => {
  try {
    if (!scorer) {
      const [model, bundle] = await Promise.all([asset('model.onnx'), asset('pronunciada-en.bin')])
      scorer = await createScorer({ lang: 'en', model, bundle, threads: 1, locateFile: () => wasmUrl })
    }
    self.postMessage({ id, words: summarizeAlignment(scorer.score(samples, target)) })
  } catch {
    self.postMessage({ id, error: true })
  }
}
