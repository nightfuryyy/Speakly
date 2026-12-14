import { test, expect } from '@playwright/test'
import { matchFiles, readPair } from '../src/batch.js'

function file(path, type = '') {
  const name = path.split('/').at(-1)
  return { name, type, webkitRelativePath: name === path ? '' : path }
}

test('matches media in selection order using the filename and folder, regardless of case', () => {
  const film = file('Library/One/Film.MP4')
  const audio = file('Library/Two/FILM.m4a')
  const other = file('extras', 'audio/aac')
  const plain = file('library/one/film.VTT')
  const english = file('LIBRARY/two/Film.En-Us.SRT')
  const extraSub = file('extras.srt')

  expect(matchFiles([english, film, extraSub, audio, plain, other])).toEqual({
    pairs: [
      { source: film, subtitle: plain, title: 'Film' },
      { source: audio, subtitle: english, title: 'FILM' },
      { source: other, subtitle: extraSub, title: 'extras' },
    ],
    unmatched: [],
  })
})

test('prefers English tags and reports media without an eligible subtitle', () => {
  const one = file('Library/One.mp4')
  const two = file('Library/Two.mp4')
  const three = file('Library/Three.mp4')
  const oneEnglish = file('Library/One.EN.srt')
  const twoEnglish = file('Library/Two.English.srt')
  const threeEnglish = file('Library/Three.ENG.vtt')

  expect(
    matchFiles([
      one,
      file('Library/One.srt'),
      oneEnglish,
      two,
      twoEnglish,
      three,
      threeEnglish,
      file('Library/Four.mp4'),
      file('Library/Four.vi.srt'),
      file('Outside/Four.en.srt'),
      file('Five.wav'),
      file('Library/Five.srt'),
      file('Library/Notes.txt'),
    ]),
  ).toEqual({
    pairs: [
      { source: one, subtitle: oneEnglish, title: 'One' },
      { source: two, subtitle: twoEnglish, title: 'Two' },
      { source: three, subtitle: threeEnglish, title: 'Three' },
    ],
    unmatched: ['Library/Four.mp4', 'Five.wav'],
  })
})

test('reports ambiguous subtitle and media names without arbitrarily picking a pair', () => {
  expect(
    matchFiles([
      file('One.mp4'),
      file('one.srt'),
      file('ONE.vtt'),
      file('Two.mp4'),
      file('Two.en.srt'),
      file('Two.English.vtt'),
      file('Two.srt'),
      file('Three.mp4'),
      file('THREE.mkv'),
      file('Three.en.srt'),
    ]),
  ).toEqual({ pairs: [], unmatched: ['One.mp4', 'Two.mp4', 'Three.mp4', 'THREE.mkv'] })
})

test('reads and parses a subtitle at the size limit without reading the source', async () => {
  const source = file('Film.mp4')
  const subtitle = {
    ...file('Film.en.vtt'),
    size: 5_000_000,
    text: async () => 'WEBVTT\n\n00:00.100 --> 00:01.000\nHello!',
  }

  const result = await readPair({ source, subtitle, title: 'Film' })
  expect(result.title).toBe('Film')
  expect(result.file).toBe(source)
  expect(result.cues).toEqual([expect.objectContaining({ start: 0.1, end: 1, text: 'Hello!' })])
})

test('rejects oversized subtitles before reading and propagates parsing failures', async () => {
  const source = file('Film.mp4')
  const subtitle = { ...file('Film.srt'), size: 5_000_001 }
  await expect(readPair({ source, subtitle, title: 'Film' })).rejects.toThrow('5 MB')

  const malformed = { ...subtitle, size: 13, text: async () => 'incorrect' }
  await expect(readPair({ source, subtitle: malformed, title: 'Film' })).rejects.toThrow(
    'Không tìm thấy lời thoại',
  )
})
