// The first six topics have shipped MP3 assets. New original lessons use device speech.
export const recordedTopics = 6

export function topicAudio(key) {
  const match = /^(\d+)-q?\d+$/.exec(key)
  return match && Number(match[1]) < recordedTopics ? '/audio/' + key + '.mp3' : null
}
