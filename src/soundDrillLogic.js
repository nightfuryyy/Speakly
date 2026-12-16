import { dictionaryUrl } from './wordTraps.js'

// Linking answers are positions between two tokens, not indexes in the button list.
export function drillOptions(row) {
  if (row.tokens) {
    return [row.answer, row.distractor].sort((a, b) => a - b).map(index => ({
      index, label: row.tokens.slice(index, index + 2).join('‿').replace(/[.?!,]+$/, ''),
    }))
  }
  return (row.syllables || row.choices).map((sound, index) => ({
    index, label: (row.syllables ? (index + 1) + '. ' : '') + '/' + sound + '/',
  }))
}

export function referenceUrl(source) {
  const dictionary = dictionaryUrl(source)
  if (dictionary) return dictionary
  try {
    const url = new URL(source)
    const origins = ['https://opentextbooks.rug.nl', 'https://www.oxfordlearnersdictionaries.com',
      'https://iastate.pressbooks.pub', 'https://campusweb.howardcc.edu']
    if (origins.includes(url.origin) && !url.search && !url.hash && !url.username && !url.password) return url.href
  } catch { /* Invalid sources never become links. */ }
  return null
}
