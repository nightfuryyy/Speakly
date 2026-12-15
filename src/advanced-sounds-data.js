import { contrasts } from './ipaPractice.js'
import { passages } from './passages.js'

// Both lexical frames are available in Speakly's bundled US voice, so the
// transfer task also works when the browser has no local English speaker.
export const recordedContrast = {
  id: 'm-t',
  phones: ['m', 't'],
  rounds: [
    { before: '', after: 'eɪk', words: ['make', 'take'] },
    { before: '', after: 'ʌtʃ', words: ['much', 'touch'] },
  ],
}
export const soundLessons = [...contrasts, recordedContrast]

// Each unit has a single focus. Markup is only for display: the continuous
// model uses the original plain English, never a queue of clipped chunks.
export const echoLessons = [
  {
    id: 'call',
    title: ['Trước cuộc họp', 'Before the meeting'],
    chunks: ['Before we start,', 'could you check your microphone?'],
    pause: 'start,',
    solo: 'Before we leave, could you close the windows?',
    soloPause: 'leave,',
  },
  {
    id: 'deadline',
    title: ['Hạn gửi bản nháp', 'A deadline'],
    chunks: ['Could you send me the draft', 'by Friday afternoon?'],
    stress: ['draft', 'Friday'],
    solo: 'Could you send me the slides by Monday morning?',
    soloStress: 'Monday',
  },
  {
    id: 'train',
    title: ['Lỡ chuyến tàu', 'Missing the train'],
    chunks: ['If we miss the train,', 'we can take a bus', 'and still get there on time.'],
    pause: 'train,',
    solo: 'If we miss the bus, we can walk to the station.',
    soloPause: 'bus,',
  },
  {
    id: 'booking',
    title: ['Xác nhận đặt bàn', 'Confirming a reservation'],
    chunks: ['I booked a table for six,', 'not for sixteen.'],
    stress: ['six', 'sixteen'],
    solo: 'I booked a table for eight, not for eighteen.',
    soloStress: 'eighteen',
  },
  {
    id: 'rain',
    title: ['Bữa sáng ngày mưa', 'A rainy morning'],
    chunks: passages[0].lines,
    audio: '/audio/reading/0-',
    stress: ['bakery', 'window', 'table', 'rain'],
    solo: 'I waited for the bus inside a small bookstore.',
    soloStress: 'bookstore',
  },
]

export function echoStep(lesson, index) {
  const n = lesson.chunks.length
  if (index > n) return { mode: 'solo', text: lesson.solo, stress: lesson.soloStress, pause: lesson.soloPause }
  const whole = index === n
  const text = whole ? lesson.chunks.join(' ') : lesson.chunks[index]
  return {
    mode: whole ? 'shadow' : 'echo',
    text,
    stress: lesson.stress?.[whole ? n - 1 : index],
    pause: lesson.pause && text.includes(lesson.pause) ? lesson.pause : undefined,
    url: lesson.audio ? lesson.audio + (whole ? 'all' : index) + '.mp3' : null,
  }
}
