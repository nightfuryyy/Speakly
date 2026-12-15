// Method questions are not requests for a tour of whichever screen is open.
// Keep the same routing for offline replies and for the instructions sent to Qwen.
const skills = [
  ['pronunciation', /\b(phat am|ngu dieu|pronunciation|pronounce|accent)\b/],
  ['vocabulary', /\b(tu vung|tu moi|nho tu|vocab(?:ulary)?|words?)\b/],
  ['grammar', /\b(ngu phap|grammar)\b/],
  ['listening', /\b(nghe|listen(?:ing)?|shadowing)\b/],
  ['speaking', /\b(noi|giao tiep|phan xa|tro chuyen|speak(?:ing)?|conversation|fluen(?:t|cy|tly))\b/],
  ['reading', /\b(doc|read(?:ing)?)\b/],
  ['writing', /\b(viet|writ(?:e|ing))\b/],
  ['beginner', /\b(mat goc|moi bat dau|tu dau|tu con so 0|beginners?|from scratch)\b/],
]

const normalize = (question) => question.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd')
  .replace(/[^a-z0-9]+/g, ' ').replace(/\b(?:nguoi|tieng) viet\b/g, '').trim()

// Known controls have fixed, verifiable instructions. Save a provider call
// and don't let an unrelated current screen or a learning tip override them.
export function speakingHelp(question, language, screen) {
  const q = normalize(question)
  if (/\b(buoi (?:luyen )?5 phut|5 minute (?:speaking )?session)\b/.test(q) && /\b((?:cac|nhung|may|bao nhieu) buoc|steps)\b/.test(q))
    return language === 'en'
      ? 'The four steps are Listen to sample → Record and improve → Respond on your own → Schedule review. When a review is due, try answering from memory before selecting Show example.'
      : 'Buổi 5 phút có 4 bước: Nghe mẫu → Ghi âm và sửa → Tự trả lời → Hẹn ôn lại. Nếu bài đã đến hạn ôn, hãy thử nhớ lại câu trả lời trước khi bấm “Xem bài mẫu”.'
  if (/\b(bai (?:hoc |tap |luyen )?da luu|saved (?:exercises?|lessons?))\b/.test(q) &&
      /\b(danh sach|xem|tim|mo|o dau|list|where|show|find|view|open)\b/.test(q))
    return language === 'en'
      ? 'For exercises saved in this browser, open Create an AI exercise and scroll to My exercises. Select Open exercise to practise again.'
      : 'Để xem các bài luyện với AI đã lưu trên trình duyệt này, mở Tạo bài luyện với AI rồi kéo xuống mục Bài của tôi. Bấm Mở bài để luyện lại.'
  if (/\bflashcards?\b/.test(q) && /\b(sao luu|back ?up)\b/.test(q))
    return language === 'en'
      ? 'Go to Review → Flashcards → Back up and restore cards. Select Download backup to save a JSON file, or Restore from backup to import one.'
      : 'Vào Ôn tập → Flashcard → Sao lưu và nhập thẻ. Bấm Tải bản sao lưu để lưu thẻ thành tệp JSON hoặc Nhập bản sao lưu để lấy lại thẻ từ tệp.'
  const explicitSpeaking = /\b(luyen noi|in speaking|on speaking|speaking (?:page|tab|practice))\b/.test(q)
  if ((screen == null || screen === 0 || explicitSpeaking) && /\b(luu (?:lai )?cau|(?:save|bookmark) (?:(?:a|the|this|my) )?sentence)\b/.test(q)
    && !/\b(cau tra loi|phong van|interview|conversation|hoi thoai|bai hat|songs?|flashcards?|phim|films?)\b/.test(q)) {
    return language === 'en'
      ? 'Open Today → Speaking. Choose your sentence and select Save sentence below it. When it says Saved, open Review → Review saved sentences to find it. Select Saved again to remove it.'
      : 'Vào Hôm nay → Luyện nói. Chọn câu rồi bấm “Lưu câu” bên dưới. Khi nút đổi thành “Đã lưu”, mở Ôn tập → Ôn câu đã lưu để xem lại. Bấm “Đã lưu” lần nữa để bỏ lưu.'
  }
  if (explicitSpeaking
    && /\b(ghi am|thu am|micro|record|microphone)\b/.test(q)) {
    return language === 'en'
      ? 'In Today → Speaking, choose a sentence and press Record. Allow microphone access, speak, then press Stop recording and Listen back.'
      : 'Vào Hôm nay → Luyện nói, chọn một câu rồi bấm Ghi âm. Cho phép dùng micrô, nói xong bấm Dừng ghi âm rồi chọn Nghe lại.'
  }
}

export function languageHelp(question) {
  const q = normalize(question)
  if (/\b(speakly|nut|man hinh|trang nay|hoi thoai|flashcard|nghe chep|theo phim|bai hat|phong van|cai dat|api key|studio|ipa|bai luyen nang cao)\b/.test(q)) return false
  return /\b(nghia la gi|co nghia gi|giai nghia|giai thich tu|phan biet|khac nhau|dich (?:cau|tu|cum|sang)|dung khi nao|khi nao dung|translate|define|meaning of|difference between|what (?:does|do) .+ mean|when (?:to|do i) use)\b/.test(q)
}

export function studyIntent(question) {
  const q = normalize(question)
  // Keep control help, next steps and named exercise shortcuts on the handbook path.
  if (/\b(bam|nhan nut|nut nao|thao tac|cai dat|mo muc|tiep theo|doi ngon ngu|dien tu|chep loi|nghe mau|giong doc|luyen tung tu)\b/.test(q)) return
  if (/\bo dau\b/.test(q) && !/\bbat dau (?:tu |hoc )?o dau\b/.test(q)) return
  if (/\b(luu|ghi am|thu am|tai ve|xoa|tao the|tao flashcard|record|save|bookmark|download|delete)\b/.test(q)) return
  if (/\b(click|tap the|button|settings|switch to|next step|import|subtitles?|individual words)\b/.test(q)) return
  if (/^(luyen noi|luyen doc|speaking practice|reading practice)$/.test(q)) return
  const method = /\b(phuong phap|cach hoc|tu hoc|meo hoc|bi quyet|hieu qua|methods?|strateg(?:y|ies)|techniques?|tips|effective(?:ly)?)\b/.test(q)
  if (!method && /\b(tao bai luyen|studio|trac nghiem|ai exercise|ai studio|ipa|bai luyen nang cao|muc nang cao|tab nang cao|4 3 2|432|thong tin thieu|advanced (?:practice|drills?)|information gap|bai hat|theo phim|nghe chep|dictation|flashcards?|songs?|films?|movies?|youtube)\b/.test(q)) return
  if (/\b(hoc the theo hai chieu|hoc flashcard|study flashcards)\b/.test(q)) return
  const skill = skills.find(([, pattern]) => pattern.test(q))?.[0]
  const english = /\b(tieng anh|anh van|hoc ta|english)\b/.test(q)
  const studying = /\b(hoc|luyen|cai thien|nang cao|bat dau|lo trinh|lam sao|the nao|muon|hay quen|how|learn(?:ing)?|study|practice|practise|improve|master|better|forgetting|fluently)\b/.test(q)
  const focusReply = /^(nghe|noi|tu vung|listening|speaking|vocabulary)$/.test(q)
  if (!method && !focusReply && !(studying && (english || skill))) return
  const minutes = Number(q.match(/\b([1-9]\d{0,2})\s*(?:phut|p|minutes?|mins?)\b/)?.[1] || 10)
  return { skill: skill || 'general', minutes }
}

const exercises = {
  general: [
    'Thử cách thay từ rồi tự nhớ. Đọc to “Can I have some tea?” (Cho tôi xin chút trà được không?). Che câu mẫu, đổi “tea” thành “water” rồi nói cả câu.\nNgày mai, thử gọi một món khác mà không nhìn mẫu. Bạn muốn luyện nghe, nói hay từ vựng trước?',
    'Change one word, then speak from memory. Say “Can I have some tea?” Hide the sentence and ask for water instead.\nTomorrow, order something different without looking. Would you like to focus on listening, speaking or vocabulary?',
  ],
  beginner: [
    'Bắt đầu bằng một mẫu câu dùng được ngay: “I like tea.” Nghe rồi nói theo. Thay “tea” bằng hai thứ bạn thích.\nNgày mai, tự nói ba câu về mình trước khi nhìn lại mẫu.',
    'Start with one useful pattern: “I like tea.” Listen and repeat it. Replace “tea” with two things you like.\nTomorrow, say three things about yourself before checking the example.',
  ],
  speaking: [
    'Luyện phản xạ bằng cách tự hỏi rồi tự đáp. Hỏi “What did you do today?” và thử đáp “I cooked dinner.”\nĐổi thành việc bạn thực sự đã làm. Thử trả lời lại ngay mà không dịch từng từ.',
    'Practise quick replies. Ask “What did you do today?” and answer “I cooked dinner.”\nChange the answer to something you actually did. Ask again and respond without translating word by word.',
  ],
  listening: [
    'Chọn đoạn nói khoảng 10 giây có lời thoại. Nghe không nhìn lời, ghi lại những gì bạn nghe được. Đối chiếu và tìm một cụm bị bỏ sót, chẳng hạn “at eight”.\nChe lời, nghe lại rồi nhắc cả câu.',
    'Choose a 10-second clip with a transcript. Listen without reading. Write what you hear, then check the transcript for a missed phrase such as “at eight”.\nHide the text, listen again and repeat the full sentence.',
  ],
  vocabulary: [
    'Học theo cụm thay vì từng từ. Ví dụ: “make a decision” là “đưa ra quyết định”. Che tiếng Anh, nhìn nghĩa rồi tự nhớ cả cụm.\nĐặt một câu về mình. Ngày mai, thử nhớ lại trước khi xem đáp án.',
    'Learn a phrase rather than a single word. Try “make a decision”. Hide it and complete “I need to ___ a decision.”\nMake your own sentence. Tomorrow, recall the phrase before checking it.',
  ],
  pronunciation: [
    'Tập phân biệt một cặp âm, chẳng hạn “ship” và “sheep”. Nghe mẫu từng từ, nói lại rồi thu cả hai từ.\nSo với mẫu, chọn một âm để sửa rồi thử lại trong câu “I see a ship.”',
    'Contrast one pair of sounds, such as “ship” and “sheep”. Listen to each, repeat it and record both words.\nCompare with the model, pick one sound to adjust, then try it in “I see a ship.”',
  ],
  grammar: [
    'Học một cấu trúc bằng cách đổi câu. So sánh “I walk to work every day” với “I walked to work yesterday”.\nĐổi “walk” thành “cycle”, tự nói hai câu rồi kiểm tra dạng quá khứ “cycled”.',
    'Practise one pattern by changing a sentence. Compare “I walk to work every day” with “I walked to work yesterday”.\nSwap “walk” for “cycle”, say both sentences and check the past form “cycled”.',
  ],
  reading: [
    'Đọc một đoạn ngắn, chưa tra từ. Tóm tắt ý chính bằng một câu bắt đầu với “This is about…”.\nĐọc lại, tìm câu làm bằng chứng rồi chỉ tra những từ cản trở bạn hiểu ý.',
    'Read a short paragraph without a dictionary. Sum up the main idea in one sentence starting with “This is about…”.\nRead again, find the line that supports your summary and check only the words blocking understanding.',
  ],
  writing: [
    'Viết hai câu về hôm nay, bắt đầu bằng “Today I…”. Nối hai ý bằng “because” nếu ý sau giải thích ý trước.\nĐọc thành tiếng, kiểm tra thì của động từ rồi viết lại câu cho rõ hơn.',
    'Write two sentences about your day, starting with “Today I…”. Join them with “because” if the second explains the first.\nRead aloud, check the verb tense and rewrite the sentence for clarity.',
  ],
}

export function studyAdvice({ skill, minutes }, language) {
  const [vi, en] = exercises[skill]
  return language === 'en'
    ? 'Try this for ' + minutes + (minutes === 1 ? ' minute: ' : ' minutes: ') + en
    : 'Bài tập ' + minutes + ' phút: ' + vi
}
