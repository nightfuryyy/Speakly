// All filters stay on this device. Only the dictionary link leaves the app,
// when the learner explicitly chooses it. Never use the source as an audio URL.
export const trapGroups = {
  rhythm: ['Trọng âm và âm nhẹ', 'Stress and weak syllables'],
  silent: ['Chữ không đọc', 'Silent letters'],
  spelling: ['Mặt chữ khác cách đọc', 'Unexpected spelling'],
  endings: ['Âm cuối và cụm âm', 'Endings and clusters'],
  workplace: ['Công việc và phỏng vấn', 'Work and interviews'],
}

function normalized(value) {
  return value.normalize('NFD').toLowerCase().replace(/\p{M}/gu, '').replace(/đ/g, 'd')
    .replace(/[^\p{L}\p{N}]+/gu, ' ').trim()
}

export function selectTraps(items, query, group) {
  const needle = normalized(query)
  const keys = needle.split(' ').filter(Boolean)
  return items.filter(item => {
    if (group === 'workplace' ? !item.workplace : group && group !== item.group) return false
    if (!keys.length) return true
    const terms = normalized([item.word, item.vi.meaning, item.en.meaning].join(' '))
    return keys.every(key => terms.includes(key))
  }).sort((a, b) => !needle ? 0 : Number(normalized(b.word) === needle) - Number(normalized(a.word) === needle))
}

export function dictionaryUrl(source) {
  try {
    const link = new URL(source)
    return link.origin === 'https://dictionary.cambridge.org' && !link.username && !link.password &&
      /^\/(?:us\/)?(pronunciation|dictionary)\/english\/[a-z0-9_-]+\/?$/i.test(link.pathname) && !link.search && !link.hash
      ? link.href : null
  } catch { return null }
}
