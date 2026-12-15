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
  {
    title: 'Hai quả xoài',
    level: 'A1',
    deviceVoiceOnly: true,
    lines: [
      'I buy two mangoes at the market.',
      'One is soft and yellow.',
      'The other one is still green.',
      'I eat the yellow one with my sister.',
      'We save the green one for later.',
    ],
    tip: 'Đọc “one” và “the other one” thành hai cụm đối chiếu. Nhấn “yellow” ở câu bốn và “green” ở câu cuối.',
  },
  {
    title: 'Hai chiếc mũ trắng',
    level: 'A1',
    deviceVoiceOnly: true,
    lines: [
      'My friend is at the train station.',
      'She has a white hat and a red bag.',
      'I see a white hat by the door.',
      'But the bag is blue.',
      'Then my friend waves from the other side.',
    ],
    tip: 'Đọc “red bag” và “blue” rõ hơn các từ xung quanh. Dừng một nhịp sau “door” rồi mới đọc “But”.',
  },
  {
    title: 'Nghe nhầm giờ họp',
    level: 'A2',
    deviceVoiceOnly: true,
    lines: [
      'Our video call kept cutting out.',
      'I heard the word three and wrote it down.',
      'Then I asked my friend to type the time in the chat.',
      'She wrote half past three.',
      'That extra half hour gave me time to eat lunch.',
    ],
    tip: 'Đọc “three” và “half past three” hai lần, lần sau nhấn “half past” để người nghe nhận ra sự khác biệt.',
  },
  {
    title: 'Đổi ca sáng thứ Sáu',
    level: 'A2',
    deviceVoiceOnly: true,
    lines: [
      'On Wednesday, my manager gave me the new schedule.',
      'I had a morning shift on Friday, but my driving test was at nine.',
      'A friend at work offered to take my shift.',
      'I took her evening shift instead.',
      'We checked the new times together before we went home.',
    ],
    tip: 'Ngắt sau “Friday” rồi nhấn “but” để báo hiệu vướng mắc. Đọc “took her” trong một nhịp.',
  },
  {
    title: 'Đôi giày dài hơn nửa cỡ',
    level: 'B1',
    deviceVoiceOnly: true,
    lines: [
      'A pair of shoes I ordered online felt tight around the toes.',
      'The nearest store had a larger pair, but only in black.',
      'I was about to settle for black when the assistant offered to check another branch.',
      'They had the brown pair I wanted and could send it over the next day.',
      'I left the store with a receipt instead of a box.',
    ],
    tip: 'Đánh dấu chỗ ngắt trước “when” ở câu ba. “Settle for” ở đây nghĩa là chấp nhận một lựa chọn chưa thật ưng ý.',
  },
  {
    title: 'Lỗi chỉ xuất hiện lần thứ hai',
    level: 'B1',
    deviceVoiceOnly: true,
    lines: [
      'During a job interview, I was asked about a problem that was hard to explain.',
      'A customer said the password link did not work, but it worked every time I tried it.',
      'Then I noticed that the customer had asked for two emails in a row.',
      'I did the same and found that only the newer link worked.',
      'We changed the message to tell people which email to open.',
    ],
    tip: 'Chia câu hai ở “but”. Nhấn “two emails”, rồi đối chiếu “only the newer link” với những lần thử trước đó.',
  },
  {
    title: 'Khi tiếng đàn lọt qua tường',
    level: 'B2',
    deviceVoiceOnly: true,
    lines: [
      'I put off talking to my neighbor for weeks because I did not want her to feel unwelcome.',
      'When I finally brought up the piano, she was surprised that I could hear it at all.',
      'She offered to give up her evening practice, which was more than I had in mind.',
      'Instead, we moved the piano away from the shared wall and tried a thick rug.',
      'I could still hear the music, but it no longer kept me awake.',
    ],
    tip: 'Đọc câu ba theo hai cụm, ngắt ở dấu phẩy. Nhấn “still” và “no longer” ở câu cuối để làm rõ điều đã thay đổi.',
  },
  {
    title: 'Con số trung bình bỏ sót điều gì?',
    level: 'B2',
    deviceVoiceOnly: true,
    lines: [
      'At first glance, our new booking form looked like a success.',
      'On average, people finished it a minute faster than before.',
      'A colleague asked us to count the people who started the form but never reached the last page.',
      'We discovered that many new visitors gave up when asked for a membership number.',
      'Making that field optional slowed down the average slightly, but more people actually booked a room.',
    ],
    tip: 'Nhấn “faster” ở câu hai. Ở câu cuối, dừng trước “but” và nhấn “more people” để phân biệt tốc độ với số người đặt phòng thành công.',
  },
]

// These are optional teaching notes, not part of the passage or its recording.
// Never attach a built-in answer to a private text or a revised server passage.
const readingChecks = [
  {
    question: 'Why did the writer stop at the bakery?',
    answer: 'It was raining, and the bakery was near the bus stop.',
    phrase: 'share my table',
    meaning: 'ngồi chung bàn với tôi',
    task: 'Mời một người lạ ngồi chung bàn ở quán đông khách.',
  },
  {
    question: 'How did the writer spend the morning after missing the train?',
    answer: 'The writer followed a walking route drawn by the guesthouse owner.',
    phrase: 'caught an afternoon train',
    meaning: 'đã đi một chuyến tàu buổi chiều',
    task: 'Kể lại kế hoạch thay thế nếu bạn lỡ chuyến tàu cuối.',
  },
  {
    question: 'How did Linh use the replies from customers?',
    answer: 'She used their ideas in the next email.',
    phrase: 'during my internship',
    meaning: 'trong thời gian thực tập',
    task: 'Nêu một việc bạn từng làm và kỹ năng bạn học được từ việc đó.',
  },
  {
    question: 'What did the team do before Monday meetings to save time?',
    answer: 'They shared an agenda on Friday and flagged decisions in advance.',
    phrase: 'in advance',
    meaning: 'từ trước',
    task: 'Đề xuất một việc có thể chuẩn bị trước cuộc họp ở nhóm bạn.',
  },
  {
    question: 'When is the new appointment?',
    answer: 'It is on Friday at ten.',
    phrase: 'hung up',
    meaning: 'đã cúp máy',
    task: 'Xác nhận lại lịch hẹn nhưng đổi ngày hoặc giờ.',
  },
  {
    question: 'How did the clerk check that it was the right bag?',
    answer: 'She asked the owner to check what was inside.',
    phrase: 'a name tag',
    meaning: 'thẻ ghi tên',
    task: 'Mô tả chiếc túi của bạn bằng hai chi tiết dễ nhận ra.',
  },
  {
    question: 'How did the presenter show the slides after the laptop stopped working properly?',
    answer: 'The organizer shared the slides from her computer.',
    phrase: 'talked through',
    meaning: 'đã giải thích lần lượt',
    task: 'Nêu một cách dự phòng nếu không thể chia sẻ màn hình.',
  },
  {
    question: 'Why did the residents suggest a trial instead of a permanent rule?',
    answer: 'They wanted to see which hours were busy before adjusting the schedule.',
    phrase: 'time slots',
    meaning: 'các khung giờ',
    task: 'Đề xuất hai khung giờ cho hai nhóm có nhu cầu khác nhau.',
  },
  {
    question: 'Which mango did the writer save for later?',
    answer: 'The writer saved the green one.',
    phrase: 'for later',
    meaning: 'để dùng sau',
    task: 'Kể tên hai món bạn mua, một món ăn ngay và một món để dành.',
  },
  {
    question: 'How does the writer know the person by the door is not the right friend?',
    answer: 'The person has a blue bag, but the friend has a red one.',
    phrase: 'from the other side',
    meaning: 'từ phía bên kia',
    task: 'Mô tả quần áo và vị trí của bạn để người khác dễ tìm.',
  },
  {
    question: 'What changed after the friend typed the time?',
    answer: 'The writer learned the meeting was at half past three, not three.',
    phrase: 'cutting out',
    meaning: 'lúc được lúc mất',
    task: 'Sửa lại một giờ hẹn bị nghe nhầm bằng mẫu “not …, but …”.',
  },
  {
    question: 'How did the writer get to the driving test without missing a shift?',
    answer: 'A friend took the morning shift, and the writer worked that evening instead.',
    phrase: 'take my shift',
    meaning: 'làm thay ca của tôi',
    task: 'Xin đổi ca và đề xuất một ca bạn có thể làm thay.',
  },
  {
    question: 'Why did the writer leave the store without a box?',
    answer: 'The brown shoes were coming from another branch the next day.',
    phrase: 'settle for',
    meaning: 'chấp nhận dù chưa thật ưng ý',
    task: 'Nêu một món bạn sẵn sàng chờ thay vì chọn tạm món khác.',
  },
  {
    question: 'What extra step helped the writer see the problem?',
    answer: 'The writer requested two emails in a row and tested both links.',
    phrase: 'in a row',
    meaning: 'liên tiếp',
    task: 'Kể về một lỗi bạn chỉ nhận ra sau khi làm lại một việc.',
  },
  {
    question: 'Why was the final solution a compromise?',
    answer: 'The neighbor could keep practicing, and the writer could sleep.',
    phrase: 'brought up',
    meaning: 'đã đề cập đến',
    task: 'Mở lời về một bất tiện rồi đề nghị cách giải quyết có lợi cho cả hai.',
  },
  {
    question: 'Why did the faster average give an incomplete picture?',
    answer: 'It did not include people who left before they finished the form.',
    phrase: 'at first glance',
    meaning: 'thoạt nhìn',
    task: 'Nêu một số liệu dễ gây hiểu nhầm và một số liệu khác cần xem kèm.',
  },
]

export function readingCheck(article, slot) {
  const original = passages[slot]
  if (!original || original.lines.length !== article.lines.length ||
      !original.lines.every((line, i) => line === article.lines[i])) return null
  return readingChecks[slot] || null
}
