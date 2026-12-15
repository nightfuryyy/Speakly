// Count bytes of the pinned, decoded files, not HTTP Content-Length (often
// compressed). A cache hit fills the same buffer but is not a new download.
async function readPart(response, destination, update) {
  if (!response.ok) throw new Error('Pronunciada asset unavailable')
  let offset = 0
  function append(bytes) {
    if (offset + bytes.length > destination.length) throw new Error('Oversized pronunciation asset')
    destination.set(bytes, offset)
    offset += bytes.length
    update(offset)
  }
  const reader = response.body?.getReader?.()
  if (reader) {
    try {
      for (;;) {
        const { value, done } = await reader.read()
        if (done) break
        append(value)
      }
    } catch (error) {
      await reader.cancel().catch(() => {})
      throw error
    }
  } else {
    append(new Uint8Array(await response.arrayBuffer()))
  }
  if (offset !== destination.length) throw new Error('Incomplete pronunciation asset')
}

async function checksum(bytes) {
  const hash = await crypto.subtle.digest('SHA-256', bytes)
  return Array.from(new Uint8Array(hash), x => x.toString(16).padStart(2, '0')).join('')
}

export async function loadModelFiles({ base, files, partSize, cache, onProgress }) {
  const total = Object.values(files).reduce((sum, file) => sum + file.size, 0)
  let loaded = 0, cached = 0, downloading = false, lastReport = 0
  function report(force) {
    const now = performance.now()
    if (!force && now - lastReport < 80) return
    lastReport = now
    onProgress({ stage: 'model', loaded, total, cached, downloading })
  }
  report(true)

  async function load([name, { size, parts, sha }]) {
    const result = new Uint8Array(size)
    const chunks = Array.from({ length: parts }, (_, i) => ({
      url: new URL(name + '.' + i, base).href,
      buffer: result.subarray(i * partSize, (i + 1) * partSize),
      loaded: 0,
      cached: false,
    }))

    async function read(chunk, response) {
      chunk.cached = !!response
      if (!response) {
        if (!downloading) {
          downloading = true
          report(true)
        }
        response = await fetch(chunk.url, { credentials: 'omit', redirect: 'error', method: 'GET' })
      }
      await readPart(response, chunk.buffer, bytes => {
        const added = bytes - chunk.loaded
        loaded += added
        if (chunk.cached) cached += added
        chunk.loaded = bytes
        report(bytes === added || bytes === chunk.buffer.length)
      })
    }

    async function replaceCached(chunk) {
      // Discard only cached bytes. Never re-fetch a good network chunk or
      // count a failed read twice, including on mixed cache/network loads.
      loaded -= chunk.loaded
      cached -= chunk.loaded
      chunk.loaded = 0
      report(true)
      await cache.delete(chunk.url).catch(() => {})
      await read(chunk, null)
    }

    for (const chunk of chunks) {
      const hit = await cache?.match(chunk.url).catch(() => null)
      if (!hit) await read(chunk, null)
      else {
        try { await read(chunk, hit) }
        catch { await replaceCached(chunk) }
      }
    }
    if (await checksum(result) !== sha) {
      const suspect = chunks.filter(chunk => chunk.cached)
      for (const chunk of suspect) await replaceCached(chunk)
      if (!suspect.length || await checksum(result) !== sha) throw new Error('Invalid pronunciation asset checksum')
    }
    if (cache) {
      for (const chunk of chunks) {
        if (chunk.cached) continue
        try { await cache.put(chunk.url, new Response(chunk.buffer.slice())) }
        catch { /* Scoring still works when storage is full. */ }
      }
    }
    return [name, result]
  }
  return Object.fromEntries(await Promise.all(Object.entries(files).map(load)))
}
