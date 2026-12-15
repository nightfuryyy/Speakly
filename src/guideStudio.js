// Recognise explicit creation requests locally. Chat text is a draft, never a
// provider call, app command, or permission to generate on its own.
const simplify = text => text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd')
const words = text => simplify(text).replace(/[^a-z0-9]+/g, ' ').trim()
const create = /^(?:(?:hay|vui long|xin|nho ban|giup toi|giup minh|ban co the|toi muon(?: ban)?|minh muon(?: ban)?|please|could you|can you|would you|i want(?: you)? to) )*(tao|soan|thiet ke|viet|lam giup|lam cho|cho (?:minh|toi)(?: xin)?|generate|create|make|write|design)\b/
const topicDelimiter = /(?:\b(?:về|chủ đề|xoay quanh|about|on(?: the topic of)?) )(.+?)[?.!]*$/iu
const onlyTopic = /\b(?:dong vat|con vat|animals?|thanh ngu|idioms?)\b/
const modes = [
  ['dialogue', /\b(?:hoi thoai|nhap vai|dialogue|roleplay|role play|conversation)\b/],
  ['song', /\b(?:bai hat|loi hat|song|lyrics)\b/],
  ['dictation', /\b(?:nghe chep|chep chinh ta|dictation)\b/],
  ['topic', /\b(?:thanh ngu|idioms?|con vat|dong vat|animals?|danh sach|list|bai nghe|luyen nghe|nghe va noi|nghe noi|nghe (?:theo|ve) chu de|noi (?:theo|ve) chu de|listening|listen and speak|speaking and listening)\b/],
  ['pronunciation', /\b(?:phat am|pronunciation|shadowing)\b/],
  ['reading', /\b(?:doc hieu|bai doc|luyen doc|reading|passage)\b/],
  ['grammar', /\b(?:ngu phap|grammar)\b/],
  ['writing', /\b(?:luyen viet|bai viet|writing)\b/],
  ['vocabulary', /\b(?:tu vung|vocabulary|flashcards?)\b/],
  ['quiz', /\b(?:trac nghiem|quiz|multiple choice)\b/],
  ['speaking', /\b(?:luyen noi|giao tiep|phong van|bai tap|bai luyen|bai hoc|practice|exercises?|lessons?|speaking|interview)\b/],
]
export function guideStudioDraft(question) {
  if (typeof question !== 'string') return null
  const input = question.trim().normalize('NFC').slice(0, 500)
  const q = words(input)
  const request = create.exec(q)
  if (!request || /\b(?:o dau|bang cach nao|the nao|nhu the nao|where|how)$/.test(q)) return null
  const tailored = topicDelimiter.exec(input)
  const command = tailored ? words(input.slice(0, tailored.index)) : q
  // After “Cho mình/tôi” (with optional “xin”), check what the learner is asking for.
  if (request[1].startsWith('cho ')) {
    const rest = command.slice(request[0].length).trimStart()
    if (/^(?:(?:duoc )?(?:hoi|biet|xem|dich|giai nghia|giai thich)|cach|chi cach|huong dan|dinh nghia|mo|tim|sao luu|khoi phuc)\b/.test(rest) || /\bda luu\b/.test(rest)) return null
  }
  if (/\bviet\b/.test(command) && /(?:^|\s)việt(?:\s|$)/iu.test(input) &&
      !/(?:^|\s)viết(?:\s|$)/iu.test(input) && !/\b(?:tao|soan|thiet ke|generate|create|make|write|design)\b/.test(command)) return null
  const match = modes.find(([, re]) => re.test(command)) ||
    (tailored && onlyTopic.test(words(tailored[1])) ? modes.find(([kind]) => kind === 'topic') : null)
  if (!match) return null
  const level = q.match(/\b[abc][12]\b/)?.[0].toUpperCase() || 'B1'
  const requested = q.match(/\b(\d+) (?:(?:cau|english) )?(?:muc|idioms?|terms?|loai|con vat|thanh ngu|dong vat|animals?|items?|entries|words?|tu|cum tu|luot|turns?|cau|sentences?)\b/)?.[1]
  let kind = match[0]
  if (kind === 'vocabulary' && requested || kind === 'speaking' && tailored && onlyTopic.test(words(tailored[1]))) kind = 'topic'
  // Keep an out-of-range count visible for correction instead of silently
  // generating a different number. The Studio validates before sending.
  const count = kind === 'topic' ? (requested ? Number(requested) : 10) : 10
  const size = kind === 'dialogue' && requested && [3, 4, 5].includes(Number(requested)) ? Number(requested) : 4
  // A topic list’s term category (idioms, animals, etc.) can appear before
  // the delimiter. Keep the full request so the Studio knows what to list.
  return { kind, level, topic: kind === 'topic' ? input : tailored?.[1].trim() || input, count, size }
}

export const guideNextStep = /^(?:(?:(?:toi|minh) )?(?:nen )?(?:hoc gi tiep(?: theo)?|lam gi tiep(?: theo)?|tiep theo|buoc tiep theo|bam (?:vao )?dau|goi y buoc tiep theo)|bay gio hoc gi|(?:what (?:should i (?:study|do|practise|practice) )?)?next(?: step)?|where (?:should|do) i click)$/

export function guideUsesCurrentContext(question) {
  if (typeof question !== 'string') return false
  const q = words(question)
  if (/^(?:(?:hay |giup toi |giup minh )?(?:dich|giai nghia|giai thich tu|viet lai)|(?:please )?(?:translate|define|what (?:does|do) .+ mean))\b/.test(q)) return false
  return guideNextStep.test(q) || /\b(?:nen hoc gi tiep|bay gio hoc gi|o dau tren man hinh|o day bam|bam nut nao|dang o buoc nao|hoc xong .* lam gi|bao nhieu .* den han|lich on hom nay|man hinh (?:nay|hien tai)|trang (?:nay|hien tai)|bai (?:nay|hien tai|dang hoc|dang mo)|chu de (?:nay|hien tai|dang hoc)|cau (?:nay|hien tai|dang hoc)|dang o dau|dang o man hinh nao|dang hoc (?:bai|chu de) (?:gi|nao)|dang luyen (?:bai|chu de|cau) (?:gi|nao)|(?:nen )?bam (?:vao )?dau|tien do (?:cua toi|cua minh|hien tai)|(?:lich on|bai dang do) (?:cua toi|cua minh)|current (?:screen|page|lesson|topic|exercise|sentence|progress|step)|this (?:screen|page|lesson|topic|exercise|sentence)|my (?:progress|review schedule)|where (?:should|do) i click|where am i|what (?:lesson|topic|exercise) am i (?:on|doing|studying))\b/.test(q)
}


// The provider may still hallucinate a status preamble despite not receiving
// any current-page data. Drop the unsupported declaration, not the advice.
export function stripUnrequestedGuideState(answer, question) {
  if (guideUsesCurrentContext(question)) return answer
  return answer.replace(/(^|[.!?]\s+|\n+)\s*(?:(?:hiện tại|bây giờ|currently|right now)[,:]?\s+)?(?:(?:trên màn hình|vì bạn đang (?:ở|mở))[^.!?\n]{1,65}|bạn đang (?:ở (?:màn hình|trang)|(?:luyện(?: tập)?|học) (?:bài|chủ đề))|(?:you are|you['’]re) (?:currently )?(?:on (?:the )?(?:(?:screen|page|lesson)\b|[^.!?\n]{1,65}\b(?:screen|page|lesson)\b)|(?:viewing|studying|practic(?:ing|sing)) (?:the )?(?:screen|page|lesson|topic)\b))[^.!?\n]*(?:[.!?]\s*|(?=\n|$))/giu, '$1').trim()
}
