export const readingTextLimit = 1300

export function limitReadingText(text) {
  return text.length <= readingTextLimit
    ? text
    : text.slice(0, readingTextLimit).replace(/[\uD800-\uDBFF]$/, '')
}

const titleAtEnd = /\b(?:Mr|Mrs|Ms|Mx|Dr|Prof|Rev|Gen|Sgt|Capt|Lt|Col|Hon)\.$/i

export function splitReadingText(text) {
  const input = limitReadingText(text).trim()
  if (!input) return []
  const parts =
    typeof Intl.Segmenter === 'function'
      ? Array.from(
          new Intl.Segmenter('en', { granularity: 'sentence' }).segment(input),
          (part) => part.segment,
        )
      : input.match(/[\s\S]+?(?:[.!?…]+["'”’)]*(?=\s|$)|$)/g)
  const lines = []
  let sentence = ''
  parts.forEach((part, index) => {
    sentence += part
    // English sentence segmenters can mistake the period in a title for a sentence ending.
    if (titleAtEnd.test(part.trimEnd()) && /^\s*\p{L}/u.test(parts[index + 1] ?? '')) return
    const line = sentence.trim()
    if (line) lines.push(line)
    sentence = ''
  })
  return lines
}

export const passages = [
  {
    title: 'Bữa sáng ngày mưa',
    level: 'A2',
    lines: [
      'It was raining when I left home, so I stopped at a bakery near the bus stop.',
      'I bought a warm roll and sat by the window.',
      'An older man asked if he could share my table.',
      'We talked about the rain until my bus came.',
    ],
    tip: 'Trong “stopped at”, đọc đuôi “-ed” thành /t/ rồi nối nhẹ âm đó với “at”.',
  },
  {
    title: 'Lỡ chuyến tàu cuối',
    level: 'B1',
    lines: [
      'I missed the last train to the coast and had to spend the night in a small town.',
      'The station clerk pointed me toward a guesthouse across the square.',
      'By morning, the owner had drawn me a map of her favorite walking route.',
      'I used it and caught an afternoon train instead.',
    ],
    tip: 'Nhấn âm đầu ở “station” và “guesthouse”, rồi nhấn âm cuối ở “afternoon”.',
  },
  {
    title: 'Giới thiệu bản thân khi phỏng vấn',
    level: 'B1',
    lines: [
      'My name is Linh, and I recently finished a course in digital marketing.',
      'During my internship, I helped a small bookstore plan its weekly emails.',
      'I enjoyed reading customer replies and using their ideas in the next email.',
      "I'd like to bring that same curiosity to your team and learn how you plan campaigns.",
    ],
    tip: "Đọc gọn “I'd” thành /aɪd/ và giữ nhẹ âm /d/ trước “like”.",
  },
  {
    title: 'Một thay đổi nhỏ ở nơi làm việc',
    level: 'B2',
    lines: [
      'Our Monday meetings kept running over because everyone arrived with a different idea of what needed attention.',
      'I suggested sharing a short agenda on Friday and asking people to flag decisions in advance.',
      'After a month, we were finishing on time, and a colleague told me she finally knew when to raise a tricky issue.',
    ],
    tip: 'Chia câu đầu thành hai cụm ở “because”. Nhấn “running over” ở cụm đầu và “different idea” ở cụm sau.',
  },
  {
    title: 'Đổi lịch hẹn qua điện thoại',
    level: 'A1',
    deviceVoiceOnly: true,
    lines: [
      'I called to change my appointment.',
      'The receptionist offered me Friday at ten.',
      'I checked my calendar and said yes.',
      'Before I hung up, I repeated the new time.',
    ],
    tip: 'Nhấn “Friday” và “ten” khi xác nhận. Ngắt nhẹ sau “Before I hung up”.',
  },
  {
    title: 'Tìm lại đồ đánh rơi',
    level: 'A2',
    deviceVoiceOnly: true,
    lines: [
      'I left my blue bag on the bus this morning.',
      'At the lost and found desk, I described the bag and gave the bus number.',
      'The clerk asked whether it had a name tag.',
      'She found it on a shelf and asked me to check what was inside.',
    ],
    tip: 'Đọc “left my” liền một nhịp, nhưng giữ nhẹ âm cuối /t/ của “left”.',
  },
  {
    title: 'Báo một sự cố trước giờ họp',
    level: 'B1',
    deviceVoiceOnly: true,
    lines: [
      'A few minutes before the meeting, my laptop stopped connecting to the shared screen.',
      'I messaged the organizer, explained the problem, and sent a copy of my slides.',
      'She shared them from her computer while I talked through the first example.',
      'Afterward, we agreed to keep an offline copy for the next meeting.',
    ],
    tip: 'Đọc theo cụm “explained the problem” và “sent a copy”. Dừng nhẹ giữa các việc đã làm.',
  },
  {
    title: 'Hai cách sử dụng một không gian chung',
    level: 'B2',
    deviceVoiceOnly: true,
    lines: [
      'Our building has one shared room, and residents disagree about how to use it.',
      'Some want a quiet place to work, while others want somewhere to hold evening classes.',
      'Instead of choosing one use permanently, we proposed a trial with separate time slots.',
      'At the end of the month, we can see which hours are busy and adjust the schedule.',
    ],
    tip: 'Dùng “while” để chuyển giữa hai ý đối lập; nhấn “quiet place” và “evening classes”.',
  },
]
