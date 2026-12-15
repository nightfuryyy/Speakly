import test from 'node:test'
import assert from 'node:assert/strict'
import { buildGuideMessages, guideAdvice } from '../src/guide.js'
import { guideStudioDraft, guideUsesCurrentContext, stripUnrequestedGuideState } from '../src/guideStudio.js'

test('explicit bilingual Studio commands make typed drafts without inferring a screen', () => {
  const draft = guideStudioDraft('Tạo cho tôi một bài học về động vật, 20 mục, A2')
  assert.equal(draft.kind, 'topic')
  assert.equal(draft.level, 'A2')
  assert.equal(draft.count, 20)
  assert.match(draft.topic, /động vật/)
  for (const [request, kind] of [
    ['Please create a B2 dictation about holiday travel', 'dictation'],
    ['Soạn bài hát về bảo vệ môi trường', 'song'],
    ['Viết bài đọc hiểu về cây xanh', 'reading'],
    ['Tạo hội thoại 4 lượt về đổi ca', 'dialogue'],
    ['Make a quiz on false cognates', 'quiz'],
    ['Tạo bài ngữ pháp về câu điều kiện', 'grammar'],
    ['Create a pronunciation exercise', 'pronunciation'],
    ['Soạn một bài luyện viết', 'writing'],
    ['Tạo giúp mình bài nghe về du lịch', 'topic'],
    ['Soạn 5 câu giao tiếp ở sân bay', 'speaking'],
    ['Cho mình 5 câu trắc nghiệm về thì quá khứ', 'quiz'],
  ]) assert.equal(guideStudioDraft(request)?.kind, kind)
  assert.equal(guideStudioDraft('Tạo 51 idiom về công việc')?.count, 51)
  assert.equal(guideStudioDraft('Tạo 51 mục thành ngữ về công việc')?.count, 51)
  for (const request of ['Làm sao tạo bài học về động vật?', 'Cách tạo bài tập?', 'Cho mình hỏi cách luyện nói', 'How can I create a quiz?', 'Do not create a lesson', 'Hôm nay bạn khỏe không?'])
    assert.equal(guideStudioDraft(request), null)
  assert.match(guideAdvice('Cách tạo bài tập?', 0, {}), /Mở Tạo bài luyện với AI/)
})

test('unrelated questions neither serialize current progress nor replay contextual replies', () => {
  const context = { screen: 0, topicName: 'Đi xe buýt', lessonTotal: 8, sharePlan: true, streakDays: 19, due: { flashcards: 2 } }
  const history = [{ role: 'assistant', contextual: true, content: 'CURRENT_STATE_ONLY' }, { role: 'assistant', content: 'Generic earlier advice' }]
  const question = 'How can I remember English words?'
  const messages = buildGuideMessages({ context, question, history, language: 'en' })
  assert.doesNotMatch(JSON.stringify(messages), /"progress"|Taking the bus|CURRENT_STATE_ONLY|Màn hình hiện tại:/)
  assert.match(JSON.stringify(messages), /Generic earlier advice/)
  assert.equal(guideUsesCurrentContext('What topic am I studying?'), true)
  assert.match(buildGuideMessages({ context, question: 'Mình đang học bài gì?' })[0].content, /Đi xe buýt/)
  assert.equal(stripUnrequestedGuideState('Bạn đang ở màn hình Luyện nói, chủ đề “Tại quán cà phê”. Hãy thử đặt ba câu.', question), 'Hãy thử đặt ba câu.')
  assert.match(stripUnrequestedGuideState("You're on the Speaking page. Try this.", 'What is this page?'), /Speaking page/)
})

test('creation mode and exact count precede the description; instructional wording in a topic is allowed', () => {
  for (const [request, kind, count] of [
    ['Tạo 20 câu thành ngữ tiếng Anh để tôi luyện', 'topic', 20],
    ['Tạo 700 câu thành ngữ về công việc', 'topic', 700],
    ['Tạo 10 idioms về cách giao tiếp', 'topic', 10],
    ['Write lyrics about how to work faster', 'song', 10],
    ['Create a quiz about animals', 'quiz', 10],
    ['Soạn bài đọc hiểu về các loài động vật', 'reading', 10],
  ]) {
    const draft = guideStudioDraft(request)
    assert.equal(draft?.kind, kind, request)
    assert.equal(draft?.count, count, request)
  }
  assert.equal(guideStudioDraft('Câu thành ngữ này dịch sang tiếng Việt là gì?'), null)
})

test('next-step shortcuts use state, translation and vocabulary questions do not', () => {
  const state = { screen: 0, phase: 'recording', topicName: 'Đi xe buýt', lessonTotal: 8 }
  for (const question of ['Tôi nên làm gì tiếp?', 'Làm gì tiếp theo?', 'Học gì tiếp?', 'Gợi ý bước tiếp theo']) {
    assert.equal(guideUsesCurrentContext(question), true)
    assert.match(buildGuideMessages({ context: state, question })[0].content, /"stage":"recording"/)
    assert.match(guideAdvice(question, 0, { stage: 'recording' }), /Dừng ghi âm/)
    assert.doesNotThrow(() => guideAdvice(question, 0, undefined))
  }
  for (const question of ['Bấm nút nào để ghi âm?', 'Mình đang ở bước nào?', 'Lịch ôn hôm nay có gì?']) {
    assert.equal(guideUsesCurrentContext(question), true)
    assert.match(buildGuideMessages({ context: state, question })[0].content, /"stage":"recording"/)
  }
  for (const question of ['Dịch câu này sang tiếng Anh: tôi đang học', 'What does “next step” mean?']) {
    assert.equal(guideUsesCurrentContext(question), false)
    assert.doesNotMatch(buildGuideMessages({ context: state, question })[0].content, /"stage":"recording"|Đi xe buýt/)
  }
  for (const premise of [
    'Hiện tại, bạn đang ở màn hình Luyện nói, chủ đề "Tại quán cà phê".',
    "You're on the Speaking page.", 'You’re on the Speaking page.',
  ]) assert.equal(stripUnrequestedGuideState(premise + ' Useful advice.', 'Tell me about vowels.'), 'Useful advice.')
  assert.equal(stripUnrequestedGuideState('On the Speaking page, choose Record.', 'How do I record?'), 'On the Speaking page, choose Record.')
})

test('keep the term category and scenario in topic drafts, including bare sentence counts', () => {
  for (const [question, count, topic] of [
    ['Tạo cho tôi 20 câu thành ngữ về công việc, A2', 20, /thành ngữ.*công việc/],
    ['Create a list of 25 idioms about money', 25, /idioms.*money/],
    ['Tạo bài nghe và nói gồm 50 câu về động vật', 50, /động vật/],
    ['Tạo 51 câu về động vật', 51, /động vật/],
    ['Tạo cho tôi 25 con vật về nông trại', 25, /con vật.*nông trại/],
  ]) {
    const actual = guideStudioDraft(question)
    assert.equal(actual?.kind, 'topic', question)
    assert.equal(actual?.count, count, question)
    assert.match(actual.topic, topic, question)
  }
  for (const question of ['Tạo bài hát ở đâu?', 'Tạo bài nghe chép bằng cách nào?']) {
    assert.equal(guideStudioDraft(question), null, question)
    assert.match(guideAdvice(question, 0, {}), /Mở Tạo bài luyện với AI/, question)
  }
})

test('polite requests for information do not prepare a new exercise', () => {
  for (const [question, answer] of [
    ['Cho tôi biết cách sao lưu flashcard', /Sao lưu và nhập thẻ.*Tải bản sao lưu/],
    ['Cho mình xin hướng dẫn sao lưu flashcard.', /Sao lưu và nhập thẻ.*Tải bản sao lưu/],
    ['Cho tôi xin được xem danh sách bài học đã lưu', /Bài của tôi.*Mở bài/],
    ['Cho mình hỏi cách khôi phục bản sao lưu flashcard', /Nhập bản sao lưu/],
    ['Cho mình xem danh sách bài học đã lưu', /Bài của tôi.*Mở bài/],
    ['Bạn có thể cho tôi danh sách bài luyện đã lưu?', /Bài của tôi/],
    ['Cho minh hoi cach tao bai tap', /Mở Tạo bài luyện với AI/],
  ]) {
    assert.equal(guideStudioDraft(question), null, question)
    assert.match(guideAdvice(question), answer, question)
  }
  assert.equal(guideStudioDraft('Cho tôi dịch từ “giao tiếp” sang tiếng Anh'), null)
  assert.equal(guideStudioDraft('Cho mình xin giải nghĩa từ “ngữ pháp”'), null)
  assert.equal(guideStudioDraft('Cho tôi một bài đọc về cách sao lưu flashcard')?.kind, 'reading')
  const quiz = guideStudioDraft('Cho mình xin 5 câu trắc nghiệm về cách xin đổi ca, B2')
  assert.equal(quiz?.kind, 'quiz')
  assert.equal(quiz?.level, 'B2')
  assert.match(quiz.topic, /xin đổi ca/)
  const terms = guideStudioDraft('Cho mình xin 12 mục thành ngữ về công việc')
  assert.equal(terms?.kind, 'topic')
  assert.equal(terms?.count, 12)
})
