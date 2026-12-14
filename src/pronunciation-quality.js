// Conservative heuristics for a preview, not calibrated measures of a speaker.
export const maxSeconds = 30
export function hasAudibleSignal(samples) {
  if (samples.length < 5600) return false
  let lively = 0
  for (let i = 0; i + 320 <= samples.length; i += 320) {
    let power = 0
    for (let j = i; j < i + 320; j++) power += samples[j] ** 2
    if (power / 320 >= 0.000016) lively++
  }
  return lively >= 10
}
export function summarizeAlignment(result) {
  if (!result || !Number.isFinite(result.prob) || result.prob < .35 ||
    (Number.isFinite(result.completeness) && result.completeness < .7) ||
    !Array.isArray(result.words) || !result.words.length) return null
  const recognized = result.words.filter(w => !w.omitted && w.end > w.start && w.prob >= .29)
  if (recognized.length / result.words.length < .65) return null
  return result.words.map(w => {
    const usable = !w.omitted && w.end > w.start && w.prob >= .29
    return {
      text: w.text,
      status: !usable ? 'unclear' : w.prob >= .75 ? 'matched' : 'practice',
      phones: (w.phones || []).map(p => ({
        ipa: p.ipa,
        status: !usable || !(p.end > p.start) || !Number.isFinite(p.prob) || p.prob < .28
          ? 'unclear' : p.prob >= .75 ? 'matched' : 'practice',
      })),
    }
  })
}
