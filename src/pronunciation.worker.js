import { createScorer } from 'pronunciada'
import wasmUrl from 'pronunciada/pronunciada-module.wasm?url'
import { assetDirectory, modelAssets, partSize } from './pronunciation-assets.js'
import { loadModelFiles } from './pronunciation-loader.js'
import { summarizeAlignment } from './pronunciation-quality.js'

let scorer
self.onmessage = async ({ data: { id, warmup, samples, target } }) => {
  const onProgress = progress => self.postMessage({ id, progress })
  try {
    if (!scorer) {
      let cache
      try { cache = await caches.open('speakly-' + assetDirectory) } catch { /* private mode */ }
      const files = await loadModelFiles({
        base: new URL(import.meta.env.BASE_URL + assetDirectory, self.location.origin),
        files: modelAssets, partSize, cache, onProgress,
      })
      // The WASM loader owns its request; don't fetch a second copy just to
      // estimate progress. The byte count above covers only the two files.
      onProgress({ stage: 'engine' })
      scorer = await createScorer({
        lang: 'en', model: files['model.onnx'], bundle: files['pronunciada-en.bin'],
        threads: 1, locateFile: () => wasmUrl,
      })
    }
    if (warmup) return self.postMessage({ id, ready: true })
    onProgress({ stage: 'scoring' })
    self.postMessage({ id, words: summarizeAlignment(scorer.score(samples, target)) })
  } catch {
    self.postMessage({ id, error: true })
  }
}
