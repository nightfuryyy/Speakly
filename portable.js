import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
const read = (name) => readFileSync('dist/' + name, 'utf8')
const data = (name, type) =>
  'data:' + type + ';base64,' + readFileSync('dist/' + name).toString('base64')
const audio = {}
for (const name of readdirSync('dist/audio', { recursive: true })) {
  if (name.endsWith('.mp3'))
    audio['/audio/' + name.replaceAll('\\', '/')] = data('audio/' + name, 'audio/mpeg')
}
const page = read('index.html')
const src = page.match(/src="\/(assets\/[^"]+\.js)"/)[1]
const href = page.match(/href="\/(assets\/[^"]+\.css)"/)[1]
const css = read(href).replace(/\/(assets\/[\w.-]+\.woff2)/g, (_, name) => data(name, 'font/woff2'))
const script =
  'window.speaklyAudio=' + JSON.stringify(audio) + ';\n' + read(src).replace(/<\/script/gi, '<\\/script')
const html = page
  .replace(/<script type="module".*?<\/script>/, () => '<script type="module">' + script + '</script>')
  .replace(/<link rel="stylesheet".*?>/, () => '<style>' + css + '</style>')
  .replaceAll('/logo.svg', data('logo.svg', 'image/svg+xml'))
  .replaceAll('/cafe.svg', data('cafe.svg', 'image/svg+xml'))
  .replaceAll('/cinema.svg', data('cinema.svg', 'image/svg+xml'))
  .replace(
    '</body>',
    () =>
      '<template id="licenses"><pre>' +
      (read('licenses.txt') + '\n' + read('film-credits.txt'))
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;') +
      '</pre></template></body>',
  )
writeFileSync('Speakly.html', html)
console.log('Created Speakly.html with ' + Object.keys(audio).length + ' recordings')
