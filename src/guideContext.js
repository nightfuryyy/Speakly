import { uiText } from './uiLanguage.js'

const sections = [
  'Luyện nói', 'Hội thoại', 'Tiến độ', 'Theo phim', 'Nghe chép', 'Phỏng vấn',
  'Thư viện', 'Ôn tập', 'Luyện đọc', 'Flashcard', 'Bài hát', 'Buổi 5 phút', 'Nâng cao',
]
// Fixed selectors and labels only. We never read page text, inputs, links or HTML.
export const guideScenes = [
  ['keys', 'dialog .keys', 'Đang nạp key và chọn giọng', 'dialog .loadEnv', 'Nạp tệp khóa'],
  ['youtube', 'dialog .ytForm', 'Thêm YouTube', 'dialog .ytForm input', 'Link YouTube'],
  ['import', 'dialog .filmInput', 'Nhập tệp phim', 'dialog .filmInput label', 'Chọn tệp'],
  ['batch', 'dialog .batchDialog', 'Nhập hàng loạt', 'dialog .batchDialog label', 'Chọn thư mục'],
  ['ai', 'dialog .settings', 'Đang cài đặt AI', 'dialog .keyOpen', 'Cấu hình nhiều key'],
  ['dialog', 'dialog .modalTitle', 'Đang mở hộp thoại', 'dialog .modalTitle button', 'Đóng hộp thoại'],
  ['mic_denied', '.micHelp', 'Micrô không khả dụng', '.micHelp', 'Xử lý lỗi micrô'],
  ['recording', '.recorder.live', 'Đang ghi âm', '.mic', 'Dừng ghi âm'],
  ['interview_summary', '.interviewEnd', 'Tổng kết phỏng vấn', '.interviewEnd .bordered', 'Tải ghi chú'],
  ['interview_finish', '[data-interview-action="summary"]', 'Đã trả lời câu cuối', '[data-interview-action="summary"]', 'Xem tổng kết'],
  ['interview_next', '[data-interview-action="next"]', 'Đã trả lời', '[data-interview-action="next"]', 'Câu tiếp'],
  ['roleplay_setup', '.roleplaySetup', 'Chọn vai và mục tiêu', '.roleplayChoices', 'Chọn tình huống'],
  ['roleplay_summary', '.roleplayRecap', 'Tổng kết nhập vai', '.roleplayRecap', 'Xem lại'],
  ['interview_feedback', '.deepQuestion', 'Đã có nhận xét phỏng vấn', '.deepQuestion', 'Câu hỏi tiếp nối'],
  ['feedback', '.result', 'Đã có nhận xét AI', '.result', 'Xem nhận xét'],
  ['transcript', '.readingDiff', 'Đã có bản chép lời', '.readingDiff', 'Xem đối chiếu'],
  ['recorded', '.sttBtn', 'Đã ghi xong, có thể chép lời', '.sttBtn', 'Chép lời'],
  ['typing', '.answer textarea', 'Đang nhập câu trả lời', '.answer textarea', 'Nhập câu trả lời'],
  ['review_recording', '.review .actions', 'Đã ghi âm', '.review .actions button', 'Nghe lại'],
  ['dictation_result', '.comparison', 'Đã chấm nghe chép', '.edits', 'Đối chiếu từng từ'],
  ['speaking_library', '.shelf', 'Kho bài nói', '.shelfFilter', 'Tìm và lọc bài'],
  ['personal_study', '.studyGrid', 'Luyện từ tài liệu', '.studyGrid .readingSetup', 'Chọn bài từ tài liệu'],
  ['flash_grade', '.fc-grade', 'Đã lật thẻ', '.fc-grade', 'Chọn lịch ôn'],
  ['flash_reveal', '.fc-card:not(.fc-revealed) ~ .fc-study-actions .fc-primary', 'Đang ôn thẻ', '.fc-card:not(.fc-revealed) ~ .fc-study-actions .fc-primary', 'Lật xem đáp án'],
  ['flash_type', '.fc-recall', 'Đang gõ đáp án flashcard', '.fc-recall input', 'Gõ đáp án'],
  ['flash_library', '.fc-library', 'Danh sách thẻ', '.fc-search', 'Tìm thẻ'],
  ['sentence_grade', '.sp-review-grades', 'Đã xem đáp án', '.sp-review-grades', 'Tự đánh giá'],
  ['sentence_reveal', '.sp-review-instruction', 'Đang ôn câu', '.sp-review-actions .sp-review-primary', 'Xem đáp án'],
  ['sentence_complete', '.sp-review-complete[data-complete="true"]', 'Hoàn thành phiên ôn tập', '.sp-review-complete', 'Hoàn thành phiên ôn tập'],
  ['flash_complete', '.fc-empty[data-complete="true"]', 'Đã hoàn thành lượt luyện', '.fc-empty', 'Đã hoàn thành lượt luyện'],
  ['roleplay_live', '.roleplayLive', 'Đang nhập vai', '.roleplayLive .sample', 'Nghe lời thoại'],
]
const defaultFocus = [
  ['.sample', 'Nghe mẫu'], ['.tryRole', 'Nhập vai theo mục tiêu'], ['.stats', 'Thống kê'],
  ['.filmSelect', 'Chọn phim'], ['.dictOptions', 'Tùy chọn bài nghe'],
  ['.interviewConfig', 'Thiết lập phỏng vấn'], ['.libraryHeading button', 'Nhập hàng loạt'],
  ['.sp-review-panel', 'Ôn câu đã lưu'], ['.readingSetup', 'Chọn bài đọc'],
  ['.fc-add', 'Thêm thẻ'], ['.songBanner .primary', 'Nghe bài hát'],
  ['.fiveMinute', 'Buổi 5 phút'], ['.advancedCards button, .advancedBack', 'Bài luyện nâng cao'],
]
const labelsEN = {
  'Đang luyện': 'Practising', 'Đã trả lời câu cuối': 'Last question answered',
  'Đã trả lời': 'Answered', 'Đang ôn thẻ': 'Reviewing a card', 'Đang ôn câu': 'Reviewing a sentence',
  'Đang nạp key và chọn giọng': 'Setting up a key and voice', 'Thêm YouTube': 'Adding a YouTube video',
  'Nhập tệp phim': 'Importing a film', 'Đang cài đặt AI': 'Configuring AI',
  'Đang mở hộp thoại': 'Dialog open', 'Micrô không khả dụng': 'Microphone unavailable',
  'Đang ghi âm': 'Recording', 'Tổng kết phỏng vấn': 'Interview summary',
  'Chọn vai và mục tiêu': 'Choosing a role and goal', 'Tổng kết nhập vai': 'Role-play summary',
  'Đã có nhận xét phỏng vấn': 'Interview feedback is ready', 'Đã có nhận xét AI': 'AI feedback is ready',
  'Đã có bản chép lời': 'Transcript is ready', 'Đã ghi xong, có thể chép lời': 'Recording ready to transcribe',
  'Đang nhập câu trả lời': 'Typing an answer', 'Đã ghi âm': 'Recording ready', 'Đã chấm nghe chép': 'Dictation scored',
  'Luyện từ tài liệu': 'Practising with materials', 'Đã lật thẻ': 'Card revealed',
  'Đang gõ đáp án flashcard': 'Typing a flashcard answer', 'Danh sách thẻ': 'Card list',
  'Đã xem đáp án': 'Answer revealed', 'Đang nhập vai': 'Role-play in progress',
  'Link YouTube': 'YouTube link', 'Chọn tệp': 'Choose file', 'Cấu hình nhiều key': 'Manage API keys',
  'Đóng hộp thoại': 'Close dialog', 'Xử lý lỗi micrô': 'Microphone troubleshooting', 'Xem lại': 'Review',
  'Câu hỏi tiếp nối': 'Follow-up question', 'Xem nhận xét': 'View feedback', 'Xem đối chiếu': 'Compare texts',
  'Chép lời': 'Transcribe', 'Tìm và lọc bài': 'Search and filter lessons', 'Chọn lịch ôn': 'Set review schedule',
  'Tự đánh giá': 'Grade yourself', 'Nghe lời thoại': 'Listen to dialogue', 'Thống kê': 'Statistics',
  'Nghe bài hát': 'Listen to song',
}
export const guideLabel = (language, label) =>
  language === 'en' && Object.hasOwn(labelsEN, label) ? labelsEN[label] : uiText(language, label)
const stages = ['listen', 'record', 'respond', 'schedule', 'complete', 'recall']
const stageLabels = {
  listen: ['Nghe mẫu', 'Listen to sample'],
  record: ['Ghi âm và sửa', 'Record and improve'],
  respond: ['Tự trả lời', 'Respond on your own'],
  schedule: ['Hẹn ôn lại', 'Schedule review'],
  complete: ['Đã hoàn thành buổi luyện', 'Session complete'],
  recall: ['Thử nhớ lại', 'Recall on your own'],
}

export function guideFocus(document, screen) {
  // Test visibility, not text; an invisible control is not the current action.
  const shown = (selector) => {
    const el = document.querySelector(selector)
    return el && !el.disabled && !el.closest('[hidden], [inert]') && el.getClientRects().length > 0 ? el : null
  }
  const live = shown('.fiveMinute[data-guide-step]')
  const routine = live?.getAttribute('data-guide-step')
  const known = guideScenes.find(([, selector]) => shown(selector))
  if (known && (known[1].startsWith('dialog') || known[0] === 'recording' || known[0] === 'mic_denied' || !live)) {
    const [id, , name, selector, label] = known
    return { id, name, selector: shown(selector) ? selector : null, label, routine }
  }
  if (stages.includes(routine)) return { id: 'practice', name: stageLabels[routine][0], selector: '.fiveMinute', label: stageLabels[routine][0], routine }
  const [selector, label] = defaultFocus[screen] || defaultFocus[0]
  return { id: 'practice', name: 'Đang luyện', selector: shown(selector) ? selector : null, label }
}

const int = (n) => Number.isSafeInteger(n) && n >= 0 ? Math.min(n, 9999) : undefined
const dialogIds = ['ai', 'voice', 'import', 'youtube', 'batch', 'topics', 'saved', 'history', 'restart', 'finish', 'ipa', 'studio']
// Only known public topic names may enter the guide context.
const topics = [
  'Tại quán cà phê', 'Du lịch & sân bay', 'Công việc', 'Mua sắm', 'Tại nhà hàng',
  'Làm quen', 'Đổi lịch hẹn', 'Đi xe buýt', 'Nhận phòng khách sạn', 'Ở phòng khám',
  'Hỏi lại bài trên lớp', 'Thương lượng kế hoạch đi chơi', 'Báo hỏng trong căn hộ', 'Xử lý đơn hàng thất lạc',
  'Mua trái cây ở chợ', 'Hẹn nhau ở nhà ga', 'Khi cuộc gọi bị rè', 'Đổi ca với đồng nghiệp',
  'Đổi hàng đã mua online', 'Phỏng vấn vị trí kiểm thử', 'Góp ý với hàng xóm', 'Đề xuất ra mắt từng bước',
]
const choose = (value, allowed) => allowed.includes(value) ? value : undefined

export function safeGuideContext(input = {}, language = 'vi') {
  const data = input && typeof input === 'object' ? input : {}
  const screen = Number.isInteger(data.screen) && sections[data.screen] ? data.screen : 0
  const English = language === 'en'
  const known = guideScenes.find(([id]) => id === data.phase)
  const routineStep = choose(data.routineStep, stages)
  const route = choose(data.route, ['five_minute', 'speaking_library', 'personal_study', 'roleplay'])
  const topic = choose(data.topicName, topics)
  const section = screen === 7 ? 'Ôn câu đã lưu' : sections[screen]
  const size = int(data.lessonTotal)
  const lessonPosition = int(data.lessonPosition)
  const due = data.due && typeof data.due === 'object' ? data.due : {}
  return {
    screen: guideLabel(language, section),
    route,
    dialog: choose(data.dialog, dialogIds),
    stage: known?.[0] || (route === 'five_minute' && routineStep ? routineStep : 'practice'),
    visibleControlHint: data.hasControl === false ? undefined : known
      ? guideLabel(language, known[4])
      : route === 'five_minute' && routineStep ? stageLabels[routineStep][Number(English)]
      : guideLabel(language, defaultFocus[screen][1]),
    lesson: (screen === 0 || screen === 1) && route !== 'roleplay' && route !== 'five_minute' && size
      ? {
          topic: topic ? uiText(language, topic) : undefined,
          level: choose(data.lessonLevel, ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']),
          position: lessonPosition >= 1 && lessonPosition <= size ? lessonPosition : undefined,
          total: size,
          recordedSentences: screen === 0 && data.sharePlan === true ? int(data.lessonRecorded) : undefined,
        } : undefined,
    routine: route === 'five_minute' && routineStep ? routineStep : undefined,
    source: choose(data.source, ['built_in', 'tidb_selected']),
    sourceStatus: choose(data.sourceStatus, ['loading', 'available', 'fallback']),
    ai: { geminiConfigured: data.geminiConfigured === true },
    progress: data.sharePlan === true ? {
      streakDays: int(data.streakDays),
      savedSentences: int(data.savedSentences),
      savedNotLoaded: int(data.savedNotLoaded),
      unfinishedFiveMinuteStep: choose(data.pendingRoutine, stages.slice(0, 4)),
      due: {
        sentences: int(due.sentences), flashcards: int(due.flashcards),
        dictationClips: int(due.dictationClips), fiveMinuteAvailable: due.fiveMinuteAvailable === true,
      },
    } : undefined,
  }
}

export function recommendGuideStep(state, language = 'vi') {
  const en = language === 'en'
  if (state.stage === 'recording') return en
    ? 'Stop the recording and listen back before changing lessons.'
    : 'Bấm Dừng ghi âm rồi Nghe lại trước khi đổi bài.'
  if (state.stage === 'mic_denied') return en
    ? 'Try microphone permission again or choose “Use an audio file” to keep practising.'
    : 'Thử lại quyền micrô hoặc chọn Dùng tệp ghi âm để tập tiếp.'
  if (state.dialog === 'finish') return en
    ? 'You reached the end. Choose “Practise again” or “Next topic”, or close the dialog.'
    : 'Bạn đã đến cuối bài. Chọn “Luyện lại”, “Chủ đề tiếp” hoặc đóng hộp thoại.'
  if (state.dialog) return en
    ? 'Finish or close the open dialog before moving to another lesson.'
    : 'Hoàn tất hoặc đóng hộp thoại đang mở trước khi sang bài khác.'
  // Do not send a learner away from unsaved notes, an answer awaiting a
  // grade, or a completed session just because another review is due.
  const actions = {
    interview_summary: en
      ? 'Select “Download notes” before leaving this interview. The notes are only available here.'
      : 'Chọn “Tải ghi chú” trước khi rời buổi phỏng vấn. Ghi chú chỉ có ở đây.',
    interview_finish: en
      ? 'Select “View summary”, then “Download notes” before leaving.'
      : 'Chọn “Xem tổng kết”, rồi “Tải ghi chú” trước khi rời buổi tập.',
    interview_next: en
      ? 'Select “Next sentence” to keep this answer and continue the interview.'
      : 'Chọn “Câu tiếp” để giữ câu trả lời và tiếp tục phỏng vấn.',
    interview_feedback: en
      ? 'Review the feedback, then choose “Practise a follow-up question”.'
      : 'Xem nhận xét rồi chọn “Luyện câu hỏi tiếp nối”.',
    roleplay_summary: en ? 'Review the answers from this role-play before starting again.' : 'Xem lại câu trả lời của buổi nhập vai trước khi luyện lại.',
    roleplay_live: en ? 'Respond to the current speaker before moving on.' : 'Trả lời lượt thoại này trước khi chuyển bài.',
    flash_reveal: en
      ? 'Recall the other side first, then choose “Flip to reveal answer”.'
      : 'Thử nhớ mặt còn lại rồi chọn “Lật xem đáp án”.',
    flash_type: en ? 'Type your answer, then choose “Check”.' : 'Gõ đáp án rồi chọn “Kiểm tra”.',
    sentence_reveal: en
      ? 'Recall the English sentence, then choose “Reveal answer”.'
      : 'Thử nhớ câu tiếng Anh rồi chọn “Xem đáp án”.',
    flash_grade: en
      ? 'Choose “Study again”, “Remembered” or “Very easy” to schedule this card.'
      : 'Chọn “Học lại”, “Nhớ rồi” hoặc “Rất dễ” để hẹn ôn thẻ này.',
    sentence_grade: en
      ? 'Choose “Hard”, “Good” or “Easy” to schedule this sentence.'
      : 'Chọn “Khó”, “Vừa” hoặc “Dễ” để hẹn ôn câu này.',
    sentence_complete: en ? 'This review session is complete. You can stop here.' : 'Bạn đã hoàn thành phiên ôn tập, có thể dừng nghỉ tại đây.',
    flash_complete: en ? 'This round of cards is complete. You can stop here.' : 'Bạn đã hoàn thành lượt luyện thẻ, có thể dừng nghỉ tại đây.',
    dictation_result: en ? 'Compare your answer word by word before moving on.' : 'Đối chiếu từng từ trong bài chép trước khi sang đoạn khác.',
    typing: en ? 'Finish typing your answer before changing lessons.' : 'Nhập xong câu trả lời trước khi đổi bài.',
    feedback: en ? 'Read the feedback before leaving this exercise.' : 'Xem nhận xét trước khi rời bài luyện này.',
    review_recording: en ? 'Listen back to this recording before moving on.' : 'Nghe lại bản ghi trước khi chuyển bài.',
    recorded: en ? 'Listen back to the recording before starting another exercise.' : 'Nghe lại bản ghi trước khi sang bài khác.',
  }
  if (Object.hasOwn(actions, state.stage)) return actions[state.stage]
  if (state.routine === 'complete' || state.stage === 'complete') return en
    ? 'This session is complete. You can stop here and return when a review is due.'
    : 'Buổi luyện đã hoàn thành. Bạn có thể nghỉ và quay lại khi đến hạn ôn.'
  if (state.routine) {
    return {
      listen: en ? 'Use “Listen to sample”, then continue to recording.' : 'Bấm Nghe mẫu rồi chuyển sang bước ghi âm.',
      record: en ? 'Record one sentence, listen back, and pick one thing to improve.' : 'Ghi một câu, nghe lại và chọn một điểm cần sửa.',
      respond: en ? 'Say or type one new sentence in English, then complete this step.' : 'Nói hoặc nhập một câu mới bằng tiếng Anh rồi hoàn tất bước này.',
      schedule: en ? 'Schedule the next review, then try recalling without the example.' : 'Hẹn ôn lại. Lần tới, thử tự nhớ trước khi mở bài mẫu.',
      recall: en ? 'Try recalling the sentence before revealing the example.' : 'Thử tự nhớ câu trước khi xem bài mẫu.',
    }[state.routine]
  }
  const progress = state.progress
  if (progress?.unfinishedFiveMinuteStep) return en
    ? 'Go to Today → Speaking and choose “Resume 5-minute session” to return to your current step.'
    : 'Vào Hôm nay → Luyện nói, chọn Tiếp tục buổi 5 phút để quay lại đúng bước đang dở.'
  if (progress?.due?.sentences > 0) return en
    ? 'Open Review → “Review saved sentences” and try one due sentence without showing the answer.'
    : 'Mở Ôn tập → Ôn câu đã lưu và thử nhớ một câu đến hạn trước khi xem đáp án.'
  if (progress?.due?.flashcards > 0) return en
    ? 'Open Review → Flashcards and review a few due cards before starting something new.'
    : 'Mở Ôn tập → Flashcard rồi ôn vài thẻ đến hạn trước khi học bài mới.'
  if (progress?.due?.dictationClips > 0) return en
    ? 'In Lessons → Dictation, review one previous mistake before starting a new clip.'
    : 'Trong Kho bài → Nghe chép, ôn lại một đoạn từng sai trước khi mở đoạn mới.'
  if (progress?.due?.fiveMinuteAvailable) return en
    ? 'Go to Today → Speaking, open the due list and choose “5-minute routine”. Try recalling the lesson without a hint.'
    : 'Vào Hôm nay → Luyện nói, mở mục cần ôn, chọn Lộ trình 5 phút và thử tự nhớ bài không dùng gợi ý.'
  return en
    ? 'If you have five minutes, open Today → Speaking → Practise for 5 minutes: listen, repeat, then respond without the example.'
    : 'Nếu có 5 phút, mở Hôm nay → Luyện nói → Luyện 5 phút: nghe mẫu, nói lại rồi tự đáp một câu không nhìn mẫu.'
}
