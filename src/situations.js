import { topics } from './lessons.js'

// Use stable keys for review dates even when topics are reordered.
const scenes = [
  ['appointment', 8, 0, 'Could we move it from three to five?',
    'Five is fully booked. What other time would work for you?',
    'Đề xuất một giờ khác và nhờ xác nhận lịch.', 'Would six',
    'Would six work? Could you confirm the new time by text?',
    'Your delivery was set for 3 p.m. We can’t deliver at five. Suggest another time and ask for confirmation.'],
  ['bus', 6, 1, 'Does this bus stop there?',
    'No, this bus goes to the station. You need a different bus.',
    'Hỏi số xe và nơi đón.', 'Which bus',
    'Which bus should I take, and where can I catch it?',
    'You need to reach the airport. Ask which bus to take and where to catch it.'],
  ['hotel', 7, 0, 'My reservation is under Lee.',
    'Your room won’t be ready until three. How can I help?',
    'Xin gửi hành lý và hỏi đường đến quán cà phê.', 'Could I leave',
    'Could I leave my bags here? Is there a café nearby?',
    'Your train leaves in two hours. Ask where to store your luggage and where to get coffee.'],
  ['class', 10, 0, 'Could you go over it again?',
    'Of course. Which part was unclear?',
    'Hỏi nghĩa của cụm từ cuối và xin một ví dụ.', 'What does',
    'What does the last phrase mean? Could you give me an example?',
    'A coworker used an unfamiliar term in a meeting. Ask for its meaning and an example.'],
  ['repair', 11, 0, 'Could someone take a look today?',
    'Our plumber is only available tomorrow. When will you be home?',
    'Nêu giờ bạn ở nhà và nhờ gọi trước.', 'I’ll be home',
    'I’ll be home until noon. Could you call before you come over?',
    'A technician needs to fix your internet. Give a time window and ask for a call before the visit.'],
  ['order', 12, 0, 'It says delivered, but I haven’t received it.',
    'I’m sorry. Would you prefer a refund or a replacement?',
    'Xin gửi lại hàng và hỏi ngày nhận.', 'I’d prefer',
    'I’d prefer a replacement. When will it arrive?',
    'A book arrived damaged. Ask for a new copy and check the arrival date.'],
]

export const situations = scenes.map(([key, topic, index, request, question, goal, starter, answer, recall]) => {
  const { name, lines, level, role } = topics[topic]
  const [phrase, , , tip] = lines[index]
  const line = phrase + ' ' + request
  return { id: 'scene-' + key, title: name, level, role, line, text: line, phrase, tip,
    category: name, question, goal, starter, answer, recall }
})
