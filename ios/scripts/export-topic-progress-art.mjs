// Reuse the credited artwork in src/Art.jsx verbatim. No new artwork, fonts or remote resources.
// Maintainer-only: node ios/scripts/export-topic-progress-art.mjs > /tmp/speakly-progress.svg
// inkscape /tmp/speakly-progress.svg --export-type=png --export-dpi=192 --export-filename=ios/Packages/SpeaklyKit/Sources/SpeaklyDesign/Resources/topic-progress-atlas.png
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const source = readFileSync(new URL('../../src/Art.jsx', import.meta.url), 'utf8')
const fragment = source.split('const illustrations = [')[1].split('export function Art')[0]
const colors = source.match(/const colors = \[([^\]]+)\]/)[1].match(/#[a-f0-9]{6}/g)
const groups = []
let depth = 0, start = 0
for (const token of fragment.matchAll(/<g(?:\s+[^<>]*?)?>|<\/g>/g)) {
  if (token[0] === '</g>') {
    if (!--depth) groups.push(fragment.slice(start, token.index + token[0].length))
  } else if (depth++ === 0) start = token.index
}
assert.equal(depth, 0)
assert.equal(groups.length, 14)
assert.equal(colors.length, 6)
const hyphenate = svg => svg.replace(/stroke(?:Width|Linecap|Linejoin|Dasharray)=/g,
  name => name.replace(/[A-Z]/g, c => '-' + c.toLowerCase()))
const tiles = Array.from({length: 22}, (_, slot) =>
  `<g transform="translate(${slot * 64} 0)"><rect width="64" height="64" fill="${colors[slot % colors.length]}"/>${hyphenate(groups[slot] ?? groups[5])}</g>`)
process.stdout.write(`<svg xmlns="http://www.w3.org/2000/svg" width="1408" height="64" viewBox="0 0 1408 64" fill="none">${tiles.join('')}</svg>\n`)
