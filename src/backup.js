// Export and restore every learning record kept in localStorage.
// API keys and AI settings are deliberately left out: a backup file is easy to share by mistake.
// Imported films and their media stay in IndexedDB; keep the original files to re-import them.
export const backupKeys = [
  'speakly-stats',
  'speakly-stars',
  'speakly-rate',
  'speakly-dictation',
  'speakly-dictation-mistakes',
  'speakly-review',
  'speakly-five-minute',
  'speakly-drills',
  'speakly-library-filters',
  'speakly-flashcards',
  'speakly-interview-profile',
]
const format = 'speakly-backup-1'

export function exportBackup() {
  const data = {}
  for (const key of backupKeys) {
    const raw = localStorage.getItem(key)
    if (raw == null) continue
    try {
      data[key] = JSON.parse(raw)
    } catch {}
  }
  return { format, exportedAt: new Date().toISOString(), data }
}

export function downloadBackup() {
  const backup = exportBackup()
  const day = backup.exportedAt.slice(0, 10)
  const link = document.createElement('a')
  link.download = 'speakly-backup-' + day + '.json'
  link.href = URL.createObjectURL(
    new Blob([JSON.stringify(backup, null, 1)], { type: 'application/json' }),
  )
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 3000)
  return Object.keys(backup.data).length
}

// Returns the keys found in the file. Throws on anything that is not a Speakly backup.
export function readBackup(text) {
  const doc = JSON.parse(text)
  if (doc?.format !== format || typeof doc.data !== 'object' || doc.data === null)
    throw Error('Tệp này không phải bản sao lưu Speakly.')
  const entries = Object.entries(doc.data).filter(([key]) => backupKeys.includes(key))
  if (!entries.length) throw Error('Bản sao lưu không có dữ liệu học.')
  return entries
}

export function restoreBackup(entries) {
  // Write everything first; the caller reloads so every screen re-reads its data.
  for (const [key, value] of entries) localStorage.setItem(key, JSON.stringify(value))
}
