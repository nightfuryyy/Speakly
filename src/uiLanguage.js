import interfaceEnglish from './ui-en.json' with { type: 'json' }
import lessonEnglish from './lessons-en.json' with { type: 'json' }

// Translate the displayed text, not the source data, stored profile values,
// lesson IDs or prompts sent back to the content and audio adapters.
const english = { ...lessonEnglish, ...interfaceEnglish }
const plurals = new Intl.PluralRules('en')
const singular = {
  'Chuỗi {count} ngày': 'Streak: {count} day',
  '{count} ngày': '{count} day',
  '{count} ngày nữa': 'in {count} day',
  'Hẹn ôn sau {count} ngày': 'Schedule review in {count} day',
  'Ngày liên tiếp': 'Consecutive day',
  'Lượt ghi âm': 'Recording',
  '{count} thẻ': '{count} card',
  '{count} thẻ mới': '{count} new card',
  '{count} thẻ đến hạn': '{count} card due',
  '{count} đoạn nghe chép': '{count} dictation clip',
  '{count} đoạn · Thứ tự ngẫu nhiên': '{count} clip · Shuffled',
  '{count} đoạn · Theo thứ tự lời thoại': '{count} clip · In dialogue order',
  'Mở lại nguồn đã dùng để ôn {count} đoạn hiện chưa có sẵn.': 'Reopen the original source to review {count} unavailable clip.',
  '{count} mục cần ôn': '{count} task due',
  '{count} câu ôn': '{count} sentence to review',
  '{count} câu đến hạn': '{count} sentence due',
  'Ôn {count} câu đến hạn': 'Review {count} due sentence',
  '{count} câu': '{count} sentence',
  '{count} câu đã lưu thuộc các bài chưa tải từ máy chủ Speakly.': '{count} saved sentence is in a lesson not yet loaded from the Speakly server.',
  '{count} mục dùng bản có sẵn': '{count} built-in item',
  '{count} mục từ máy chủ Speakly': '{count} item from the Speakly server',
  'Xem {count} chủ đề mới': 'View {count} new topic',
  '{count} từ': '{count} word',
  '{count} từ cần ôn': '{count} word to review',
  '{count} bài · Nghe từng dòng, tự nhớ và điền từ': '{count} song · Listen line by line, recall and fill in the blanks',
  'Khôi phục sẽ thay thế {count} nhóm dữ liệu học hiện có trên trình duyệt này. Tiếp tục?': 'Restoring this backup will replace {count} existing study data group in this browser. Continue?',
  'Đã tải bản sao lưu gồm {count} nhóm dữ liệu.': 'Downloaded a backup with {count} data group.',
  'API liệt kê {count} model phù hợp. Danh sách không xác nhận hạn mức còn lại.': 'The API listed {count} compatible model. This does not confirm remaining quota.',
}

export const UI_LANGUAGE_KEY = 'speakly-ui-language'
export const DEFAULT_UI_LANGUAGE = 'vi'

export function normalizeUiLanguage(value) {
  return value === 'en' ? 'en' : DEFAULT_UI_LANGUAGE
}

export function readUiLanguage(storage) {
  try {
    return normalizeUiLanguage(storage.getItem(UI_LANGUAGE_KEY))
  } catch {
    return DEFAULT_UI_LANGUAGE
  }
}

export function uiText(language, phrase, values) {
  const one = language === 'en' && Object.hasOwn(singular, phrase)
    && plurals.select(values?.count) === 'one'
  const message = one ? singular[phrase]
    : language === 'en' && Object.hasOwn(english, phrase) ? english[phrase] : phrase
  return typeof message === 'string' && values
    ? message.replace(/\{([A-Za-z][A-Za-z0-9_]*)\}/g, (match, name) =>
        Object.hasOwn(values, name) ? String(values[name]) : match,
      )
    : message
}
