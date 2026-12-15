import { test, expect } from '@playwright/test'
import { interview, colleagues } from './helpers/dialogues.js'

const button = (page, name) => page.getByRole('button', { name, exact: true })
const click = (page, name) => button(page, name).click()
const description = page => page.getByLabel('Bạn muốn luyện tình huống nào?')
const saved = page => page.evaluate(() => Object.keys(localStorage)
  .filter(key => key.startsWith('speakly-dialogue-v1-')).map(key => JSON.parse(localStorage.getItem(key))))
const fits = async page =>
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
const gemini = 'https://generativelanguage.googleapis.com/**'
const respond = (route, value) => route.fulfill({
  json: { candidates: [{ content: { parts: [{ text: JSON.stringify(value) }] } }] },
})

async function setup(page) {
  await click(page, 'Cài đặt Gemini để tạo hội thoại')
  await page.locator('#key').fill('AQ.mockOnly')
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(page, 'Lưu cài đặt')
}

test('mobile interview: explicit generation, preview, edit, save, offline replay, recap and deletion', async ({ page }) => {
  const calls = []
  await page.route(gemini, route => {
    calls.push(route.request().postDataJSON())
    return respond(route, interview)
  })
  await page.addInitScript(() => {
    localStorage.setItem('speakly-interview-profile', JSON.stringify({ title: 'PRIVATE_PROFILE' }))
    speechSynthesis.speak = utterance => { window.latestSpeech = utterance.text }
  })
  await page.setViewportSize({ width: 320, height: 720 })
  await page.goto('/')
  await click(page, 'Hội thoại')
  await fits(page)
  await click(page, 'Tạo hội thoại với AI')
  await click(page, 'Phỏng vấn xin việc')
  const original = await description(page).inputValue()
  expect(original).toContain('chăm sóc khách hàng')
  await page.getByLabel('Số lượt').selectOption('3')
  await page.getByLabel('Trình độ').selectOption('B2')
  await setup(page)
  await expect(description(page)).toHaveValue(original)
  await expect(page.locator('.dialogueStudio')).toContainText('Gemini nhận mô tả')
  expect(calls).toHaveLength(0)
  await fits(page)
  await click(page, 'Tạo với Gemini')
  await expect(page.locator('.dialogueScript li')).toHaveCount(3)
  await expect(page.locator('.dialogueScript')).toContainText(interview.turns[2].answerVi)
  await fits(page)
  expect(calls).toHaveLength(1)
  const prompt = calls[0].contents[0].parts[0].text
  expect(prompt).toContain(original)
  expect(prompt).toContain('exactly 3 exchanges at CEFR B2')
  expect(JSON.stringify(calls)).not.toMatch(/PRIVATE_PROFILE|AQ.mockOnly|inlineData/)
  expect(await saved(page)).toEqual([])
  await click(page, 'Sửa yêu cầu')
  await expect(description(page)).toHaveValue(original)
  await description(page).fill(original + ' Giọng điệu thân thiện.')
  await click(page, 'Tạo với Gemini')
  await click(page, 'Lưu hội thoại')
  await expect(page.getByRole('status')).toContainText('Đã lưu hội thoại')
  expect(await saved(page)).toEqual([{ ...interview, level: 'B2' }])
  expect(calls[1].contents[0].parts[0].text).toContain('Giọng điệu thân thiện')
  await page.reload()
  await click(page, 'Hội thoại của tôi')
  await expect(page.locator('.savedDialogue')).toContainText(interview.title)
  await fits(page)
  await click(page, 'Luyện ngay')
  await expect(page.locator('.roleplayLive h3')).toHaveText(interview.turns[0].en)
  await page.getByText('Dịch và gợi ý', { exact: true }).click()
  await expect(page.getByText(interview.turns[0].vi)).toBeVisible()
  await click(page, 'Nghe câu trả lời mẫu')
  await expect.poll(() => page.evaluate(() => window.latestSpeech)).toBe(interview.turns[0].answer)
  await fits(page)
  await click(page, 'Nhập câu trả lời')
  await page.locator('.answer textarea').fill('I received a call about a late delivery.')
  await expect(page.locator('.offlineFeedback')).toContainText(interview.turns[0].answer)
  await click(page, 'Lượt tiếp theo')
  await expect(page.locator('.roleplayLive h3')).toHaveText(interview.turns[1].en)
  await click(page, 'Bỏ qua')
  await click(page, 'Xem tổng kết')
  await expect(page.locator('.roleplayRecap')).toContainText('1/3 lượt đã trả lời')
  await click(page, 'Bắt đầu buổi mới')
  page.once('dialog', dialog => dialog.accept())
  await click(page, 'Xóa ' + interview.title)
  await expect(page.locator('.savedDialogue')).toHaveCount(0)
  expect(await saved(page)).toEqual([])
  expect(calls).toHaveLength(2)
  await click(page, 'Hội thoại theo chủ đề')
  await expect(button(page, 'Nhập vai theo mục tiêu')).toBeVisible()
})

test('coworkers: managed Gemini quota falls back to Groq text, coaching does not replace the script', async ({ page }) => {
  const calls = []
  const origin = 'http://127.0.0.1:4184'
  await page.route(origin + '/**', async route => {
    const { pathname, search } = new URL(route.request().url())
    if (pathname === '/__speakly/config') return route.fulfill({ json: { gemini: 1, groq: 1, geminiRender: true } })
    if (pathname === '/__speakly/provider') {
      const call = route.request().postDataJSON()
      calls.push(call)
      if (call.slot === 'server-gemini-1')
        return route.fulfill({ status: 429, json: { error: { quotaScope: 'project' } } })
      const payload = calls.length === 2 ? colleagues : { meaning: 'Đã đề xuất giờ mới.', reply: 'Unexpected prompt?' }
      return route.fulfill({ json: { choices: [{ message: { content: JSON.stringify(payload) } }] } })
    }
    if (pathname.startsWith('/__speakly/')) return route.fulfill({ status: 404 })
    return route.fulfill({ response: await page.request.get(pathname + search) })
  })
  await page.goto(origin + '/#hoi-thoai')
  await click(page, 'Tạo hội thoại với AI')
  await click(page, 'Trao đổi với đồng nghiệp')
  await page.getByLabel('Trình độ').selectOption('A2')
  await expect(page.locator('.dialogueStudio')).toContainText('Groq có thể nhận cùng văn bản')
  expect(calls).toHaveLength(0)
  await click(page, 'Tạo với Gemini hoặc Groq')
  await expect(page.locator('.dialogueStudio')).toContainText('A2 · Groq')
  await expect(page.locator('.dialogueScript li')).toHaveCount(4)
  expect(calls.map(call => call.slot)).toEqual(['server-gemini-1', 'server-groq-1'])
  const prompt = calls[0].data.contents[0].parts[0].text
  expect(prompt).toContain('đồng nghiệp')
  expect(calls[1].data.messages).toEqual([{ role: 'user', content: prompt }])
  await click(page, 'Luyện ngay (không lưu)')
  await click(page, 'Nhập câu trả lời')
  await page.locator('.answer textarea').fill('How about three?')
  await click(page, 'Nhận xét với Gemini hoặc Groq')
  await expect(page.locator('.result')).toContainText('Đã đề xuất giờ mới.')
  await click(page, 'Lượt tiếp theo')
  await expect(page.locator('.roleplayLive h3')).toHaveText(colleagues.turns[1].en)
  expect(await saved(page)).toEqual([])
  expect(calls).toHaveLength(3)
})

test('English quota alert is safe, survives language changes and respects the cooldown', async ({ page }) => {
  let calls = 0
  await page.route(gemini, route => {
    calls++
    return route.fulfill({ status: 429, headers: { 'Retry-After': '120', 'access-control-expose-headers': 'Retry-After' },
      json: { error: { message: 'private provider details' } } })
  })
  await page.goto('/#hoi-thoai')
  await click(page, 'Tạo hội thoại với AI')
  await setup(page)
  await click(page, 'Phỏng vấn xin việc')
  await page.locator('.uiLanguagePicker').selectOption('en')
  await click(page, 'Generate with Gemini')
  await expect(page.getByRole('alert')).toContainText('AI rate limit reached (429).')
  await expect(page.getByRole('alert')).not.toContainText('private provider')
  await click(page, 'Generate with Gemini')
  await expect(page.getByRole('alert')).toContainText('AI rate limit reached (429).')
  await page.locator('.uiLanguagePicker').selectOption('vi')
  await expect(page.getByRole('alert')).toContainText('Đã chạm giới hạn AI (429).')
  expect(calls).toBe(1)
})

test('malformed responses and storage failures preserve input and cannot silently save anything', async ({ page }) => {
  let calls = 0
  await page.route(gemini, route => respond(route, ++calls === 1 ? { ...colleagues, turns: [] } : colleagues))
  await page.goto('/#hoi-thoai')
  await click(page, 'Tạo hội thoại với AI')
  await setup(page)
  await description(page).fill('Chủ đề gsk_fakeFixture')
  await click(page, 'Tạo với Gemini')
  await expect(page.getByRole('alert')).toContainText('bỏ khóa API')
  expect(calls).toBe(0)
  await description(page).fill('Đổi lịch họp với đồng nghiệp vào sáng thứ hai')
  await click(page, 'Tạo với Gemini')
  await expect(page.getByRole('alert')).toContainText('chưa đúng định dạng')
  await expect(description(page)).toHaveValue(/sáng thứ hai/)
  await expect(button(page, 'Lưu hội thoại')).toHaveCount(0)
  await click(page, 'Tạo với Gemini')
  await page.evaluate(() => {
    const put = Storage.prototype.setItem
    Storage.prototype.setItem = function (key, value) {
      if (key.startsWith('speakly-dialogue-v1-')) throw new Error('Full')
      return put.call(this, key, value)
    }
  })
  await click(page, 'Lưu hội thoại')
  await expect(page.getByRole('alert')).toContainText('Chưa lưu được')
  expect(await saved(page)).toEqual([])
  await click(page, 'Luyện ngay (không lưu)')
  await expect(page.locator('.roleplayLive h3')).toHaveText(colleagues.turns[0].en)
  expect(calls).toBe(2)
})

test('cancel, settings change and exit discard delayed replies, never save or retry', async ({ page }) => {
  await page.addInitScript(() => {
    const fetch = window.fetch
    window.pending = []
    window.fetch = (url, init) => {
      if (!String(url).startsWith('https://generativelanguage.googleapis.com/')) return fetch(url, init)
      return new Promise(resolve => window.pending.push({
        signal: init.signal,
        late: data => resolve(Response.json({ candidates: [{ content: { parts: [{ text: JSON.stringify(data) }] } }] })),
      }))
    }
  })
  await page.setViewportSize({ width: 375, height: 740 })
  await page.goto('/#hoi-thoai')
  await click(page, 'Tạo hội thoại với AI')
  await setup(page)
  await click(page, 'Trao đổi với đồng nghiệp')
  for (const action of ['Hủy', 'Xóa key', 'Hội thoại theo chủ đề']) {
    await click(page, 'Tạo với Gemini')
    await expect(page.getByRole('status')).toContainText('Đang tạo hội thoại')
    if (action === 'Xóa key') await click(page, 'Cài đặt AI')
    await click(page, action)
    expect(await page.evaluate(() => window.pending.at(-1).signal.aborted)).toBe(true)
    await page.evaluate(value => window.pending.at(-1).late(value), colleagues)
    await expect(page.locator('.dialogueScript, [role="alert"]')).toHaveCount(0)
    if (action === 'Xóa key') await setup(page)
  }
  expect(await page.evaluate(() => window.pending.length)).toBe(3)
  expect(await saved(page)).toEqual([])
  await page.locator('.uiLanguagePicker').selectOption('en')
  await click(page, 'Create an AI dialogue')
  await click(page, 'Job interview')
  await expect(page.getByRole('textbox', { name: 'What situation would you like to practise?' })).toHaveValue(/customer service/)
  await expect(button(page, 'Generate with Gemini')).toBeEnabled()
  await fits(page)
})
