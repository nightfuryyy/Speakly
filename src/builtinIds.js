// Progress and audio keys for the original topic, film, dialogue and reading
// catalogs are positional. Those slots are append-only: edits keep their ID.
// New entries can instead specify a permanent slug independently of sort order.
export function builtinSlug(kind, item, index) {
  if (kind === 'ipa') return 'u-' + Array.from(item.sound, c => c.codePointAt(0).toString(16)).join('-')
  if (kind === 'word') return item.word.toLowerCase()
  if (item.id) return item.id
  if (kind === 'watch') {
    // Links have no legacy index. Keep their IDs when the shelf is rearranged.
    let hash = 2166136261
    for (const c of item.url) hash = Math.imul(hash ^ c.charCodeAt(0), 16777619)
    return 'link-' + (hash >>> 0).toString(36)
  }
  return kind + '-' + index
}

export function builtinId(kind, item, index) {
  return kind + ':' + builtinSlug(kind, item, index)
}
