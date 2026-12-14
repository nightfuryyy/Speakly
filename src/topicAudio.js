import { topics } from './lessons.js'

// The first six topics have shipped MP3 assets. New original lessons use device speech.
export const recordedTopics = 6

export function topicAudio(key, target) {
  const match = /^(\d+)-(q?)(\d+)$/.exec(key)
  if (!match || Number(match[1]) >= recordedTopics) return null
  const topic = topics[match[1]]
  const line = match[3]
  const original = match[2] ? topic.questions[line]?.en : topic.lines[line]?.[0]
  // Never play an old bundled recording for a newly edited English line.
  return target != null && target !== original ? null : '/audio/' + key + '.mp3'
}
