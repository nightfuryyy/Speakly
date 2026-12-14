import { parseSubs } from './subtitles.js'

const mediaExtension =
  /\.(?:3gp|aac|aif|aiff|avi|flac|m4a|m4v|mka|mkv|mov|mp3|mp4|mpeg|mpg|oga|ogg|ogv|opus|wav|webm|wma|wmv)$/i
const subtitleExtension = /\.(?:srt|vtt)$/i
const englishSuffix = /\.(?:en(?:-[a-z]{2})?|eng|english)$/i

export function matchFiles(files) {
  const media = []
  const mediaCounts = new Map()
  const englishSubtitles = new Map()
  const plainSubtitles = new Map()

  for (const file of files) {
    const path = file.webkitRelativePath || file.name
    const folder = path.slice(0, path.lastIndexOf('/') + 1)
    const title = file.name.replace(/\.[^.]+$/, '')
    const key = (folder + title).toLowerCase()

    if (subtitleExtension.test(file.name)) {
      const tagged = englishSuffix.test(title)
      const subtitleKey = tagged ? key.replace(englishSuffix, '') : key
      const subtitles = tagged ? englishSubtitles : plainSubtitles
      const candidates = subtitles.get(subtitleKey) || []
      candidates.push(file)
      subtitles.set(subtitleKey, candidates)
    } else if (/^(?:audio|video)\//i.test(file.type || '') || mediaExtension.test(file.name)) {
      media.push({ source: file, path, title, key })
      mediaCounts.set(key, (mediaCounts.get(key) || 0) + 1)
    }
  }

  const pairs = []
  const unmatched = []
  for (const { source, path, title, key } of media) {
    const candidates = englishSubtitles.get(key) || plainSubtitles.get(key)
    if (mediaCounts.get(key) === 1 && candidates?.length === 1) {
      pairs.push({ source, subtitle: candidates[0], title })
    } else {
      unmatched.push(path)
    }
  }
  return { pairs, unmatched }
}

export async function readPair({ source, subtitle, title }) {
  if (subtitle.size > 5_000_000) throw Error('Vui lòng chọn phụ đề nhỏ hơn 5 MB.')
  const cues = parseSubs(await subtitle.text())
  return { title, file: source, cues }
}
