import dialogues from './dialogues.json' with { type: 'json' }
import { scoreListening } from './dictation.js'
import { passages } from './passages.js'

const copy = (vi, en) => ({ vi, en })

// Keep the words pinned to their shipped MP3s, even if a remote lesson
// replaces a passage or reorders the film catalog mid-exercise.
function sentence(line, duration, phrase, vi, en) {
  return {
    url: '/audio/reading/3-' + line + '.mp3',
    text: passages[3].lines[line],
    duration, phrase, meaning: copy(vi, en),
  }
}

function dialogue(id, duration, phrase, vi, en) {
  const { url, lines, film } = dialogues[id]
  return { url, text: lines.join(' '), film, duration, phrase, meaning: copy(vi, en) }
}

export const microClips = [
  sentence(1, 5.90, 'in advance', 'trước khi việc đó diễn ra', 'before something happens'),
  dialogue(12, 6.99, "It's not my fault", 'Đó không phải lỗi của tôi', 'I’m not responsible for it'),
  sentence(0, 5.86, 'running over', 'kéo dài quá giờ dự kiến', 'lasting longer than planned'),
  dialogue(11, 8.28, 'What brings you', 'Điều gì đưa bạn đến đây?', 'What is the reason for your visit?'),
  sentence(2, 6.30, 'raise a tricky issue', 'nêu một vấn đề khó xử', 'bring up a difficult subject'),
  dialogue(21, 7.25, 'turned it on', 'đã bật nó lên', 'switched it on'),
  dialogue(17, 5.09, 'have to', 'phải làm gì đó', 'need to'),
  dialogue(20, 8.61, 'choose to be alone', 'chủ động chọn ở một mình', 'decide to spend time alone'),
]

// Accept alternative writing of these particular utterances, not arbitrary
// substitutions. Keep the original alignment unless the variant is better.
export function compareMicro(clip, typed) {
  const original = scoreListening(clip.text, typed)
  const variant = typed
    .replace(/\bisn['’]?t\b/gi, 'is not')
    .replace(/\bit is\b/gi, "it's")
    .replace(/\bi am\b/gi, "I'm")
    .replace(/\bdo not\b/gi, "don't")
    .replace(/\bdoes not\b/gi, "doesn't")
    .replace(/\bgate keepers\b/gi, 'gatekeepers')
    .replace(/\b(?:um+|uh+)\W+(?=i['’]?m searching\b)/gi, '')
  if (variant === typed) return original
  const alternate = scoreListening(clip.text, variant)
  return alternate.score > original.score ? alternate : original
}

// A missed phrase gets one diagnosis, not a separate question per word.
export function gapsFor(edits) {
  const gaps = []
  let gap
  for (const edit of edits) {
    if (edit.type === 'correct') {
      gap = null
      continue
    }
    if (!gap) {
      gap = { expected: [], actual: [] }
      gaps.push(gap)
    }
    if (edit.expected) gap.expected.push(edit.expected)
    if (edit.actual) gap.actual.push(edit.actual)
  }
  return gaps.map(({ expected, actual }) => ({ expected: expected.join(' '), actual: actual.join(' ') }))
}

const mainIdea = copy('Đoạn này chủ yếu kể về điều gì?', 'What is the main idea?')

function story(index, duration, gist, detail) {
  const passage = passages[index]
  return {
    url: '/audio/reading/' + index + '-all.mp3',
    text: passage.lines.join(' '),
    level: passage.level,
    duration,
    questions: [{ prompt: mainIdea, ...gist }, detail],
  }
}

// Separate recordings from the short dictations. The second question is
// withheld until the first decision, and the choices paraphrase the audio.
export const gistClips = [
  story(0, 11.56, {
    choices: [
      copy('Tìm người quen bị lỡ xe', 'Looking for a friend who missed the bus'),
      copy('Trú mưa và trò chuyện khi chờ xe', 'Sheltering from the rain and chatting while waiting for a bus'),
      copy('Mời một người lạ cùng đi xe', 'Inviting a stranger to take a bus ride'),
    ],
    answer: 1,
    evidence: 'We talked about the rain',
  }, {
    prompt: copy('Điều gì khiến cuộc trò chuyện kết thúc?', 'What ended the conversation?'),
    choices: [
      copy('Mưa tạnh', 'The rain stopped'),
      copy('Tiệm bánh đóng cửa', 'The bakery closed'),
      copy('Xe buýt đến', 'The bus arrived'),
    ],
    answer: 2,
    evidence: 'until my bus came',
  }),
  story(1, 13.57, {
    choices: [
      copy('Đổi kế hoạch vì lỡ chuyến tàu cuối', 'Changing plans after missing the last train'),
      copy('Đến bờ biển để vẽ bản đồ', 'Visiting the coast to draw a map'),
      copy('Tìm đường về nhà ga vì đi lạc', 'Finding the station after getting lost'),
    ],
    answer: 0,
    evidence: 'missed the last train to the coast',
  }, {
    prompt: copy('Cuối cùng người kể rời thị trấn bằng cách nào?', 'How did the speaker finally leave town?'),
    choices: [
      copy('Đi bộ theo bản đồ ra biển', 'Walking to the coast using the map'),
      copy('Đi tàu vào buổi chiều', 'Taking an afternoon train'),
      copy('Đi chuyến tàu đầu tiên buổi sáng', 'Taking the first morning train'),
    ],
    answer: 1,
    evidence: 'caught an afternoon train instead',
  }),
  story(2, 17.21, {
    choices: [
      copy('Quảng cáo một khóa học cho khách hàng', 'Promoting a course to customers'),
      copy('Hướng dẫn nhân viên hiệu sách gửi email', 'Teaching bookstore employees to send emails'),
      copy('Giới thiệu kinh nghiệm để ứng tuyển vào một nhóm', 'Presenting relevant experience to join a team'),
    ],
    answer: 2,
    evidence: 'bring that same curiosity to your team',
  }, {
    prompt: copy('Phản hồi của khách hàng được dùng vào việc gì?', 'How were customer replies used?'),
    choices: [
      copy('Gợi ý nội dung cho email kế tiếp', 'To shape the next email'),
      copy('Quyết định thời gian gửi thư', 'To decide when to send the emails'),
      copy('Chọn sách mới để nhập về', 'To choose new books to stock'),
    ],
    answer: 0,
    evidence: 'using their ideas in the next email',
  }),
]
