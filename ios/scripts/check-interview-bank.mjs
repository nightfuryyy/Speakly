import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
const ios = fileURLToPath(new URL('../', import.meta.url))
const root = resolve(process.argv.slice(2).find(arg => arg !== '--write') || join(ios, '..'))
const file = name => join(root, 'src', name)
const source = file('interviewBank.js')
const sha = createHash('sha256').update(readFileSync(source)).digest('hex')
assert.equal(sha,'555740bfc83844b650c184778606f0e1b2b2e9eaafec4fa7efc24c9376acb4e7',
  'Check the v60 interview changes before replacing Swift fixtures.')
const {interviewTracks: tracks, interviewLevels: levels} = await import(pathToFileURL(source).href)
const en = {...JSON.parse(readFileSync(file('ui-en.json'))),...JSON.parse(readFileSync(file('lessons-en.json')))}
assert.deepEqual(tracks.map(track => track.id), ['general', 'software', 'product', 'sales'])
assert.deepEqual(levels, ['Mới đi làm', 'Có kinh nghiệm', 'Quản lý'])
const quote = text => {
  assert.ok(typeof text === 'string' && text.trim().length > 0)
  assert.doesNotMatch(text, /[\u0000-\u001f\\]|https?:\/\/|__speakly|data:audio|\.mp3/i)
  return JSON.stringify(text)
}
const lines = [
  '// Derived only from v60 public interviewBank.js and matching EN labels.',
  '// Recheck with node ios/scripts/check-interview-bank.mjs',
  '// Required Notice: Copyright (c) 2026 QuanNDbk98',
  'extension InterviewTrack {',
  '    public static let bundled: [InterviewTrack] = [',
]
for (const track of tracks) {
  assert.equal(track.questions.length,6)
  assert.equal(new Set(track.questions.map(q=>q.en.toLowerCase())).size,6)
  lines.push('        InterviewTrack(id: '+quote(track.id)+', title: '+quote(track.title)+',',
             '                       titleEN: '+quote(en[track.title])+', questions: [')
  for (const q of track.questions) {
    lines.push('            InterviewPrompt(',
      '                en: '+quote(q.en)+',','                vi: '+quote(q.vi)+',',
      '                tip: '+quote(q.tip)+',','                tipEN: '+quote(en[q.tip])+',',
      '                example: '+quote(q.example)+')' + ',')
  }
  lines.push('        ]),')
}
lines.push('    ]','}', '')
const output = lines.join('\n')
const target = join(ios, 'Packages/SpeaklyKit/Sources/SpeaklyCore/InterviewBank.swift')
if (process.argv.includes('--write')) writeFileSync(target,output)
assert.ok(readFileSync(target,'utf8') === output, 'iOS interview bank drifted from v60')
console.log('Verified four interview tracks, 24 bilingual prompts, hints and examples, three experience settings.')
