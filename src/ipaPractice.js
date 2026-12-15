// Broad General American transcription. Each row has the same onset and
// coda on both sides: only the target phoneme changes. Three independent
// lexical contexts per contrast; do not ask a device voice to read IPA.
function contrast(group, left, right, frames) {
  return {
    id: left + '-' + right,
    group,
    phones: [left, right],
    rounds: frames.map(([before, after, a, b]) => ({ before, after, words: [a, b] })),
  }
}

export const contrasts = [
  contrast('vowel', 'ɪ', 'i', [
    ['ʃ', 'p', 'ship', 'sheep'], ['s', 't', 'sit', 'seat'], ['f', 't', 'fit', 'feet'],
  ]),
  contrast('vowel', 'ɛ', 'æ', [
    ['b', 'd', 'bed', 'bad'], ['b', 't', 'bet', 'bat'], ['s', 'nd', 'send', 'sand'],
  ]),
  contrast('vowel', 'ʊ', 'u', [
    ['f', 'l', 'full', 'fool'], ['p', 'l', 'pull', 'pool'], ['l', 'k', 'look', 'Luke'],
  ]),
  contrast('vowel', 'ʌ', 'ɑ', [
    ['k', 'p', 'cup', 'cop'], ['k', 't', 'cut', 'cot'], ['l', 'k', 'luck', 'lock'],
  ]),
  contrast('vowel', 'ɝ', 'ɛ', [
    ['b', 'd', 'bird', 'bed'], ['h', 'd', 'heard', 'head'], ['t', 'n', 'turn', 'ten'],
  ]),
  contrast('glide', 'ɛ', 'eɪ', [
    ['ɡ', 't', 'get', 'gate'], ['m', 't', 'met', 'mate'], ['s', 'l', 'sell', 'sale'],
  ]),
  contrast('glide', 'eɪ', 'aɪ', [
    ['l', 't', 'late', 'light'], ['m', 'l', 'mail', 'mile'], ['b', 't', 'bait', 'bite'],
  ]),
  contrast('glide', 'oʊ', 'aʊ', [
    ['b', 't', 'boat', 'bout'], ['t', 'n', 'tone', 'town'], ['l', 'd', 'load', 'loud'],
  ]),
  contrast('glide', 'ɔɪ', 'aɪ', [
    ['b', '', 'boy', 'buy'], ['v', 's', 'voice', 'vice'], ['t', '', 'toy', 'tie'],
  ]),
  contrast('consonant', 'θ', 's', [
    ['', 'ɪn', 'thin', 'sin'], ['', 'ɪk', 'thick', 'sick'], ['', 'ɪŋ', 'thing', 'sing'],
  ]),
  contrast('consonant', 'ð', 'd', [
    ['', 'eɪ', 'they', 'day'], ['', 'ɛn', 'then', 'den'], ['', 'oʊz', 'those', 'doze'],
  ]),
  contrast('consonant', 's', 'ʃ', [
    ['', 'ɪp', 'sip', 'ship'], ['', 'i', 'see', 'she'], ['', 'ɑk', 'sock', 'shock'],
  ]),
  contrast('consonant', 's', 'z', [
    ['', 'ɪp', 'sip', 'zip'], ['bʌ', '', 'bus', 'buzz'], ['aɪ', '', 'ice', 'eyes'],
  ]),
  contrast('consonant', 'tʃ', 'dʒ', [
    ['', 'ɪn', 'chin', 'gin'], ['', 'ip', 'cheap', 'jeep'], ['ɹɪ', '', 'rich', 'ridge'],
  ]),
  contrast('consonant', 'f', 'v', [
    ['', 'æn', 'fan', 'van'], ['', 'aɪn', 'fine', 'vine'], ['seɪ', '', 'safe', 'save'],
  ]),
  contrast('consonant', 'p', 'b', [
    ['', 'ɪn', 'pin', 'bin'], ['', 'æt', 'pat', 'bat'], ['', 'ɑɹk', 'park', 'bark'],
  ]),
  contrast('consonant', 't', 'd', [
    ['', 'u', 'two', 'do'], ['', 'aʊn', 'town', 'down'], ['koʊ', '', 'coat', 'code'],
  ]),
  contrast('consonant', 'k', 'ɡ', [
    ['', 'oʊt', 'coat', 'goat'], ['', 'æp', 'cap', 'gap'], ['bæ', '', 'back', 'bag'],
  ]),
  contrast('consonant', 'l', 'ɹ', [
    ['', 'aɪt', 'light', 'right'], ['', 'eɪn', 'lane', 'rain'], ['', 'ɑk', 'lock', 'rock'],
  ]),
  contrast('consonant', 'n', 'ŋ', [
    ['sɪ', '', 'sin', 'sing'], ['θɪ', '', 'thin', 'thing'], ['wɪ', '', 'win', 'wing'],
  ]),
  contrast('consonant', 'm', 'b', [
    ['', 'aɪ', 'my', 'by'], ['', 'eɪl', 'mail', 'bail'], ['', 'æt', 'mat', 'bat'],
  ]),
  contrast('consonant', 'm', 'n', [
    ['', 'æp', 'map', 'nap'], ['si', '', 'seem', 'seen'], ['ti', '', 'team', 'teen'],
  ]),
  contrast('consonant', 'w', 'j', [
    ['', 'ɛt', 'wet', 'yet'], ['', 'oʊk', 'woke', 'yoke'], ['', 'u', 'woo', 'you'],
  ]),
  contrast('consonant', 'h', 'w', [
    ['', 'ɪl', 'hill', 'will'], ['', 'eɪ', 'hay', 'way'], ['', 'ɛɹ', 'hair', 'wear'],
  ]),
]

const voiceless = new Set(['θ', 's', 'ʃ', 'tʃ', 'f', 'p', 't', 'k', 'h'])
export const isVoiced = sound => !voiceless.has(sound)

export function localUsVoice(voices) {
  return voices.find(voice => voice.localService && /^en[-_]US$/i.test(voice.lang))
}
