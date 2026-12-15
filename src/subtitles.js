// Subtitle times and all editing coordinates are expressed in seconds.
const stamp = /^(?:(\d+):)?(\d{1,2}):(\d{2})(?:[.,](\d{1,3}))?$/
export function seconds(value) {
  const m = value.match(stamp)
  if (!m || +m[2] >= 60 || +m[3] >= 60) return NaN
  return +(m[1] || 0) * 3600 + +m[2] * 60 + +m[3] + Number('0.' + (m[4] || 0))
}
export function clock(t, fraction = false) {
  const n = Math.max(0, Math.round(t * 100))
  const pad = (x) => String(x).padStart(2, '0')
  return (
    (n >= 360000 ? Math.floor(n / 360000) + ':' : '') +
    pad(Math.floor(n / 6000) % 60) +
    ':' +
    pad(Math.floor(n / 100) % 60) +
    (fraction ? '.' + pad(n % 100) : '')
  )
}
function tokens(raw) {
  return raw
    .replace(/\{\\[^}]*\}|<[^>]*>|\[[^\]]*\]|\([^)]*\)|[♪♫]/g, ' ')
    .replace(/&(?:#39|apos);/gi, "'")
    .replace(/&quot;/gi, '"')
    .replace(/&nbsp;/gi, ' ')
    .replace(/&amp;/gi, '&')
    .trim()
    .split(/\s+/)
    .filter((s) => /[a-z0-9]/i.test(s))
}
function timedWords(raw, start, end) {
  const parts = raw.split(/<(\d[\d:]*[.,]\d+)>/g)
  let at = start
  const words = []
  for (let i = 0; i < parts.length; i += 2) {
    const stop = i + 1 < parts.length ? seconds(parts[i + 1]) : end
    if (!(stop >= at && stop <= end)) return timedWords(raw.replace(/<[^>]+>/g, ''), start, end)
    const labels = tokens(parts[i])
    const weights = labels.map((w) => Math.sqrt(w.replace(/[^a-z0-9]/gi, '').length))
    const total = weights.reduce((a, b) => a + b, 0)
    let sum = 0
    if (stop > at)
      labels.forEach((word, j) => {
        const from = at + (sum / total) * (stop - at)
        sum += weights[j]
        words.push({
          word,
          start: from,
          end: at + (sum / total) * (stop - at),
          estimated: labels.length > 1,
        })
      })
    at = stop
  }
  return words
}
export function parseSubs(text) {
  const cues = []
  // Match timing lines directly so files without blank lines still work.
  const raw = text.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n')
  const matches = [...raw.matchAll(/^[ \t]*(\d[\d:,.]*)[ \t]*-->[ \t]*(\d[\d:,.]*)[^\n]*/gm)]
  for (let i = 0; i < matches.length; i++) {
    const match = matches[i],
      start = seconds(match[1]),
      end = seconds(match[2])
    if (!(start >= 0 && end > start && end - start <= 60)) continue
    const line = raw
      .slice(match.index + match[0].length, matches[i + 1]?.index)
      .trim()
      .split(/\n[ \t]*\n/)[0]
      .replace(/\n\d+\s*$/, '')
    if (line.length > 1500) continue
    const words = timedWords(line, start, end)
    let group = []
    for (const [j, w] of words.entries()) {
      group.push(w)
      if (
        j === words.length - 1 ||
        (/[.!?]["”’']?$/.test(w.word) && !/^(Mr|Mrs|Ms|Dr|St|Prof)\.$/i.test(w.word))
      ) {
        cues.push({
          start: group[0].start,
          end: w.end,
          words: group,
          cueStart: start,
          cueEnd: end,
          speakerChange: /^\s*[-–—]/.test(line) || /<v\s/i.test(line),
          text: group.map((x) => x.word).join(' '),
          split: group.length !== words.length && words.some((x) => x.estimated),
        })
        group = []
      }
    }
  }
  if (!cues.length)
    throw Error('Không tìm thấy lời thoại. Hãy dùng phụ đề tiếng Anh .srt hoặc .vtt có mốc thời gian.')
  return cues.sort((a, b) => a.start - b.start)
}

// When there are no word timestamps, favour a nearby dip in the audio
// over cutting through a syllable. This remains a timing estimate.
export function align(words, audio, offset) {
  const { samples, rate, origin } = audio
  let last
  return words.map((w, i) => {
    const start = last ?? w.start + offset
    let end = w.end + offset
    if (w.estimated && words[i + 1]?.estimated && Math.abs(w.end - words[i + 1].start) < 0.001) {
      const radius = Math.min(0.17, (end - start) * 0.45, (words[i + 1].end - w.end) * 0.45)
      const guess = end
      let best = Infinity
      for (let t = guess - radius; t < guess + radius; t += 0.008) {
        const pos = Math.round((t - origin) * rate)
        if (pos < 0 || pos >= samples.length) continue
        let energy = 0
        for (let k = pos - 150; k < pos + 150; k += 5) energy += Math.abs(samples[k] || 0)
        const score = energy + (0.21 * Math.abs(t - guess)) / radius
        if (score < best) {
          best = score
          end = t
        }
      }
      last = end
    } else last = null
    return { ...w, start, end }
  })
}

// Keep the original timing of each part. Never join across a long silence,
// an obvious speaker change, or an already-complete sentence.
export function joinFragments(cues) {
  const result = []
  for (const cue of cues) {
    const prev = result.at(-1)
    if (
      prev &&
      !/[.!?…]["”’']?$/.test(prev.text) &&
      !cue.speakerChange &&
      cue.start >= prev.end - 0.02 &&
      cue.start - prev.end < 0.85 &&
      cue.end - prev.start <= 15 &&
      prev.words.length + cue.words.length <= 40
    ) {
      prev.end = cue.end
      prev.text += ' ' + cue.text
      prev.words.push(...cue.words)
      prev.split ||= cue.split
    } else result.push({ ...cue, words: [...cue.words] })
  }
  return result
}

// A rolling caption track can keep its first line visible until the third
// starts. Its display end is not the end of that line's speech. Detect the
// pattern across the track before correcting individual ends; a few crossing
// cues (e.g. people talking over each other) are not enough.
export function nativeCaptionCues(rows) {
  const sorted = rows.filter(r=>Number.isFinite(r?.start)&&Number.isFinite(r?.end)&&
    r.start>=0&&r.end>r.start&&r.end-r.start<=60&&typeof r.text==='string'&&r.text.length<=1500)
    .sort((a,b)=>a.start-b.start)
    .filter((r,i,all)=>!i||r.start!==all[i-1].start||r.end!==all[i-1].end||r.text!==all[i-1].text)
  function overlap(i) {
    const [line,next,third] = [sorted[i],sorted[i+1],sorted[i+2]]
    return next && third && next.start-line.start>=.18 && third.start-next.start>=.18 &&
      line.end-next.start>=.15
  }
  const isHeld = i => overlap(i) && Math.abs(sorted[i].end-sorted[i+2].start)<=.055
  let candidates=0, held=0
  for(let i=0;i<sorted.length-2;i++) {
    if(!overlap(i)) continue
    candidates++
    if(isHeld(i)) held++
  }
  const rolling = held>=5 && held/candidates >= .7
  const cues=[]
  for(let i=0;i<sorted.length;i++) {
    const {start,end:displayEnd,text}=sorted[i]
    const end = rolling && isHeld(i) ? sorted[i+1].start : displayEnd
    const spoken = timedWords(text,start,end)
    if(!spoken.length) continue
    cues.push({
      start,end,cueStart:start,cueEnd:end,words:spoken,text:spoken.map(w=>w.word).join(' '),
      speakerChange:/^\s*[-–—]/.test(text)||/<v\s/i.test(text),
      // Keep entire original caption rows; per-word times are still estimates.
      captionNoise:/[♪♫]|[\[(]\s*(?:music|singing|applause|cheering|crowd noise|inaudible)\b/i.test(text),
    })
  }
  return cues
}
