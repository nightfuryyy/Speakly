const assets = {}
function decodeBytes(base64) {
  const string = atob(base64)
  const bytes = new Uint8Array(string.length)
  for (let i=0;i<string.length;i++) bytes[i] = string.charCodeAt(i)
  return bytes
}
async function scoreLocal(audio, text) {
  if (!Object.hasOwn(targets, text)) return '[]'
  const pcm = new Int16Array(decodeBytes(audio).buffer)
  const samples = Float32Array.from(pcm, value => value / 32768)
  if (samples.length > 16000 * maxSeconds || !hasAudibleSignal(samples)) return '[]'
  const scorer = await createScorer({lang:'en',model:assets.model,bundle:assets.bundle,threads:1})
  try {
    const aligned = scorer.score(samples, targets[text])
    const words = summarizeAlignment(aligned)
    if (!words) return '[]'
    for (const [i, word] of words.entries()) {
      for (const [j, phone] of word.phones.entries()) {
        if (phone.status !== 'unclear') phone.percent = Math.round(100 * aligned.words[i].phones[j].prob)
      }
    }
    return JSON.stringify(words)
  } finally { scorer.free() }
}
