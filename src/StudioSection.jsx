import React from 'react'
import { Studio } from './Studio.jsx'
import { AudioStudio } from './AudioStudio.jsx'
import { audioKinds, audioPrompt, audioInstructions, validateAudio } from './studioAudio.js'

const studioAudioPlugins = Object.freeze(Object.fromEntries(audioKinds.map(kind => [
  kind, {
    ...(kind === 'dictation' ? { vi: 'Nghe chép', en: 'Dictation' } : { vi: 'Học qua bài hát', en: 'Practice song' }),
    schema: '{' + audioPrompt(kind) + '}', instructions: audioInstructions(kind),
    validate: data => validateAudio(kind, data), Component: AudioStudio,
  },
])))

export function StudioSection(props) {
  return <Studio {...props} plugins={studioAudioPlugins} />
}
