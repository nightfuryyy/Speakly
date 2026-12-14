// Keep playable blobs separate from the small searchable records. Never persist
// API configuration, player objects, object URLs or microphone recordings.
import { openMedia } from './movieAudio'
export function newTitleId() {
  return (
    crypto.randomUUID?.() ??
    Array.from(crypto.getRandomValues(new Uint32Array(4)), (n) => n.toString(16)).join('-')
  )
}
function connect() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open('speakly-library', 1)
    req.onupgradeneeded = () => {
      req.result.createObjectStore('titles', { keyPath: 'id' })
      req.result.createObjectStore('media')
    }
    req.onerror = () => reject(req.error)
    req.onsuccess = () => resolve(req.result)
  })
}
async function run(mode, access) {
  const db = await connect()
  try {
    return await new Promise((resolve, reject) => {
      const tx = db.transaction(['titles', 'media'], mode)
      tx.onabort = () => reject(tx.error || Error('Không thể cập nhật thư viện.'))
      const req = access(tx.objectStore('titles'), tx.objectStore('media'))
      tx.oncomplete = () => resolve(req?.result)
    })
  } finally {
    db.close()
  }
}
export const catalog = () => run('readonly', (titles) => titles.getAll())
export const removeTitle = (id) =>
  run('readwrite', (titles, media) => {
    titles.delete(id)
    media.delete(id)
  })
// Only use this for the "import a folder" flow. Importing the same folder again
// should pick up new episodes without storing a second copy of every video.
export async function pairIdentity({ source, subtitle }) {
  if (!crypto.subtle) return undefined
  const part = source.webkitRelativePath || source.name
  const signature = JSON.stringify([
    part,
    source.size,
    source.lastModified,
    subtitle.name,
    subtitle.size,
    subtitle.lastModified,
  ])
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(signature))
  return 'pair-' + Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('')
}
export async function addTitle({ title, cues, youtube, generated, file, id = newTitleId() }) {
  const entry = {
    id,
    title,
    cues: cues.map(({ start, text }) => ({ start, text })),
    youtube,
    generated,
    added: Date.now(),
    bytes: file?.size || 0,
  }
  await run('readwrite', (titles, media) => {
    titles.add(entry)
    media.add({ file, cues }, id)
  })
  return entry
}
export async function loadTitle(entry) {
  const data = await run('readonly', (_, media) => media.get(entry.id))
  const cues = data?.cues || entry.cues
  if (entry.youtube) return { ...entry, cues }
  const file = data instanceof Blob ? data : data?.file
  if (!file) throw Error('Không tìm thấy tệp. Hãy nhập lại nguồn này.')
  return { ...entry, cues, media: await openMedia(file) }
}

// Reopening an unsaved import should restore its missed words without saving
// the file, transcript, or video link to localStorage.
export async function practiceId(source, cues) {
  if (!crypto.subtle) return newTitleId()
  const key = JSON.stringify([source, cues.map(({ start, end, text }) => [start, end, text])])
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(key))
  return 'practice-' + Array.from(new Uint8Array(hash), (b) => b.toString(16).padStart(2, '0')).join('')
}
