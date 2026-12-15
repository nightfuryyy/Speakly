import { test, expect } from '@playwright/test'
import { hydrogen, models } from '../src/gemini.js'

const gemini = 'https://generativelanguage.googleapis.com/**'
const click = (p, name) => p.getByRole('button', { name, exact: true }).click()
const reply = (route, value) =>
  route.fulfill({
    json: { candidates: [{ content: { parts: [{ text: JSON.stringify(value) }] } }] },
  })
async function setup(p, route) {
  await p.goto(route)
  await click(p, 'Cài đặt AI')
  await p.locator('#key').fill('AQ.mockKeyOnly')
  await p
    .getByRole('dialog')
    .getByRole('checkbox', { name: /Free Tier/ })
    .check()
  await click(p, 'Lưu cài đặt')
}
async function respond(p, text) {
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill(text)
  await click(p, 'Nhận xét với Gemini')
}

test('QA questions recover from Hydrogen 503; blank usage preserves feedback, follow-up and summary', async ({
  page,
}) => {
  await page.setViewportSize({ width: 375, height: 812 })
  const questions = [
    {
      en: 'How do you prioritize tests?',
      vi: 'Bạn ưu tiên kiểm thử thế nào?',
      tip: 'Nêu một rủi ro cụ thể.',
    },
    { en: 'How do you document a defect?', vi: 'Bạn mô tả lỗi thế nào?', tip: 'Nêu các bước tái hiện.' },
    { en: 'What do you automate first?', vi: 'Bạn tự động hóa gì trước?', tip: 'Giải thích lý do.' },
  ]
  const feedback = {
    content: 'Bạn đã nêu được một rủi ro cụ thể.',
    meaning: '',
    pronunciation: 'Invalid: text only',
    focus: 'tests',
    usage: '   ',
    suggestion: 'I prioritize risks to our customers.',
    reply: 'Which risk matters most?',
    translation: 'Rủi ro nào quan trọng nhất?',
    hint: 'Nêu tác động tới khách hàng.',
  }
  const sent = []
  await page.route(gemini, (route) => {
    const request = route.request()
    sent.push({ url: request.url(), data: request.postDataJSON() })
    if (sent.length === 1)
      return route.fulfill({ status: 503, headers: { 'Retry-After': '60' }, json: {} })
    return reply(route, sent.length === 2 ? { questions } : feedback)
  })
  await setup(page, '/#phong-van')
  await page.getByLabel('Vị trí ứng tuyển').fill('QA engineer')
  await click(page, 'Tạo câu hỏi với Gemini')
  await expect(page.locator('.interview h3')).toHaveText(questions[0].en)
  const source = page.locator('.interviewQuestionSource')
  await expect(source).toContainText(models[0])
  await expect(source).toContainText(hydrogen)
  await expect(page.getByLabel('Model cho buổi phỏng vấn')).toHaveValue('')
  await page.getByText('Dịch & gợi ý', { exact: true }).click()
  await expect(page.getByText(questions[0].vi)).toBeVisible()
  await expect(page.getByText(questions[0].tip)).toBeVisible()
  await respond(page, 'I prioritize customer risks.')
  const result = page.locator('.result')
  await expect(result).toContainText(feedback.content)
  await expect(result).toContainText(feedback.suggestion)
  await expect(result).toContainText(models[0])
  await expect(result).not.toContainText('Cách dùng từ')
  await expect(result).not.toContainText(feedback.pronunciation)
  await expect(result.locator('p:empty')).toHaveCount(0)
  expect(await page.evaluate(() => document.body.scrollWidth)).toBe(375)
  expect(sent).toHaveLength(3)
  expect(sent[0].url).toContain(hydrogen)
  expect(sent[0].data.generationConfig.thinkingConfig).toEqual({ thinkingLevel: 'LOW' })
  expect(sent[1].data.contents).toEqual(sent[0].data.contents)
  for (const { url, data } of sent.slice(1)) {
    expect(url).toContain(models[0])
    expect(data.generationConfig).toEqual({ responseMimeType: 'application/json' })
    expect(data.contents[0].parts[0].text).toContain('QA engineer')
  }
  await click(page, 'Luyện câu hỏi tiếp nối')
  await expect(page.locator('.interview h3')).toHaveText(feedback.reply)
  await page.getByText('Dịch & gợi ý', { exact: true }).click()
  await expect(page.getByText(feedback.translation)).toBeVisible()
  await expect(page.getByText(feedback.hint)).toBeVisible()
  for (const q of questions.slice(1)) {
    await click(page, 'Bỏ qua')
    await expect(page.locator('.interview h3')).toHaveText(q.en)
  }
  await click(page, 'Bỏ qua')
  await expect(page.locator('.sessionStats div').nth(1).locator('strong')).toHaveText('1')
  await expect(page.locator('.interviewEnd')).toContainText(feedback.content)
})

test('roleplay keeps meaning-only feedback on model-specific 429, including the recap', async ({
  page,
}) => {
  const urls = []
  await page.route(gemini, (route) => {
    urls.push(route.request().url())
    if (urls.length === 1)
      return route.fulfill({
        status: 429,
        json: {
          error: {
            details: [
              { violations: [{ quotaDimensions: { model: models[0] } }] },
              { retryDelay: '50s' },
            ],
          },
        },
      })
    return reply(route, { meaning: 'Bạn đã gọi đúng đồ uống.', usage: null })
  })
  await setup(page, '/#hoi-thoai')
  await click(page, 'Nhập vai theo mục tiêu')
  await page.getByLabel('Số lượt').selectOption('3')
  await click(page, 'Bắt đầu')
  await respond(page, 'One iced latte, please.')
  await expect(page.locator('.result')).toContainText('Bạn đã gọi đúng đồ uống.')
  await expect(page.locator('.result')).not.toContainText('Cách dùng từ')
  expect(urls).toHaveLength(2)
  expect(urls[0]).toContain(models[0])
  expect(urls[1]).toContain(models[1])
  await click(page, 'Lượt tiếp theo')
  await click(page, 'Bỏ qua')
  await click(page, 'Xem tổng kết')
  await expect(page.locator('.roleplayRecap')).toContainText('1 lượt có góp ý AI')
  await expect(page.locator('.roleplayRecap')).toContainText('Bạn đã gọi đúng đồ uống.')
})

test('audio coaching reuses one transcript and the same WAV; pronunciation can stand alone', async ({
  page,
}) => {
  const uploads = []
  let transcripts = 0
  await page.route(gemini, (route) => {
    const r = route.request()
    if (r.url().endsWith('interactions')) {
      transcripts++
      expect(r.postDataJSON().model).toBe('gemini-transcribe-1')
      return route.fulfill({ json: { steps: [{ content: [{ text: 'An iced latte.' }] }] } })
    }
    uploads.push(r.postDataJSON().contents[0].parts[1].inlineData)
    if (uploads.length === 1) return route.fulfill({ status: 503, json: {} })
    return reply(route, { pronunciation: 'Chú ý âm cuối.', focus: 'iced', usage: '' })
  })
  await setup(page, '/')
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')
  await click(page, 'Nhận xét với Gemini')
  await expect(page.locator('.result')).toContainText('Chú ý âm cuối.')
  await expect(page.locator('.result .focusWord')).toHaveText('Luyện từ “iced”')
  await expect(page.locator('.result')).not.toContainText('Cách dùng từ')
  expect(transcripts).toBe(1)
  expect(uploads).toHaveLength(2)
  expect(uploads[0].mimeType).toBe('audio/wav')
  expect(uploads[0]).toEqual(uploads[1])
})

test('empty and malformed feedback preserve the answer and failover exhaustion never loops', async ({
  page,
}) => {
  let requests = 0
  await page.route(gemini, (route) => {
    requests++
    if (requests === 1)
      return reply(route, { usage: '  ', pronunciation: 'Invalid: no audio', hint: 'orphan' })
    if (requests === 2)
      return route.fulfill({ json: { candidates: [{ content: { parts: [{ text: '{' }] } }] } })
    return route.fulfill({
      status: 503,
      headers: { 'Retry-After': '55', 'Access-Control-Expose-Headers': 'Retry-After' },
      json: {},
    })
  })
  await setup(page, '/#hoi-thoai')
  const text = 'One tea, please.'
  await respond(page, text)
  for (const count of [1, 2]) {
    await expect(page.getByRole('alert')).toContainText('định dạng chưa phù hợp')
    await expect(page.locator('.answer textarea')).toHaveValue(text)
    expect(requests).toBe(count)
    await click(page, 'Nhận xét với Gemini')
  }
  await expect(page.getByRole('alert')).toContainText('503')
  await expect(page.getByRole('alert')).toContainText('55 giây')
  await click(page, 'Nhận xét với Gemini')
  await expect(page.getByRole('alert')).toContainText('Hãy chờ thêm')
  await expect(page.locator('.answer textarea')).toHaveValue(text)
  expect(requests).toBe(4)
})
