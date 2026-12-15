import { test, expect } from '@playwright/test'

const button = (page, name) => page.getByRole('button', { name, exact: true })

async function openOnlineGuide(page, hash = '#nam-phut') {
  // A deliberately delayed transport lets us deliver late replies even
  // after the browser would normally have rejected an aborted fetch.
  await page.addInitScript(() => {
    const nativeFetch = window.fetch
    window.questions = []
    window.fetch = (url, init) => {
      if (!String(url).startsWith('https://api.groq.com/')) return nativeFetch(url, init)
      return new Promise(resolve => {
        window.questions.push({
          body: JSON.parse(init.body),
          signal: init.signal,
          reply: content => resolve(Response.json({ choices: [{ message: { content } }] })),
          throttle: () => resolve(Response.json({}, { status: 429, headers: { 'Retry-After': '30' } })),
        })
      })
    }
  })
  await page.goto('/' + hash)
  await button(page, 'Cài đặt AI').click()
  await button(page, 'Giọng đọc và khóa Gemini, Groq').click()
  await page.getByLabel('Nạp tệp khóa').setInputFiles({
    name: '.env', mimeType: 'text/plain', buffer: Buffer.from('GROQ_API_KEY_1=gsk_dummyFixture'),
  })
  await expect(page.getByRole('dialog').getByRole('status')).toContainText('Đã đọc tệp')
  await page.getByLabel('Giọng đọc mặc định').selectOption('device')
  await page.getByRole('checkbox', { name: /Tôi đã kiểm tra/ }).check()
  await button(page, 'Dùng cấu hình này').click()
  await button(page, /^Trợ lý(?: ảo)? Speakly$/).click()
}
async function ask(page, text = 'Help', index = 0) {
  await page.locator('.guideForm input').fill(text)
  await page.locator('.guideForm button').click()
  await expect.poll(() => page.evaluate(() => window.questions.length)).toBe(index + 1)
}
const reply = (page, text) => page.evaluate(text => window.questions.at(-1).reply(text), text)
const aborted = page => expect.poll(() => page.evaluate(() => window.questions.at(-1).signal.aborted)).toBe(true)

for (const action of ['close', 'step', 'language', 'source']) {
  test('late guide replies are discarded on ' + action, async ({ page }) => {
    await openOnlineGuide(page, action === 'source' ? '#thu-vien' : '#nam-phut')
    if (action === 'step') await page.locator('.fiveMinute .sample').click()
    await ask(page)
    if (action === 'close') await button(page, 'Đóng trợ lý').click()
    if (action === 'step') await button(page, 'Sang bước ghi âm').click()
    if (action === 'language') await page.locator('.uiLanguagePicker').selectOption('en')
    if (action === 'source') await button(page, 'Bài học từ máy chủ Speakly').click()
    await aborted(page)
    await reply(page, 'Stale answer')
    if (action === 'close') await button(page, /^Trợ lý(?: ảo)? Speakly$/).click()
    await expect(page.locator('.guideLog')).not.toContainText('Stale answer')
    await ask(page, 'Help again', 1)
    await reply(page, 'Current answer')
    await expect(page.locator('.guideLog')).toContainText('Current answer')
  })
}

test('another tab revoking consent clears history and aborts the in-flight request', async ({ page, context }) => {
  await openOnlineGuide(page)
  const consent = page.locator('.guideProgressConsent input')
  await expect(consent).not.toBeChecked()
  await consent.check()
  await ask(page, 'Tôi nên học gì tiếp?')
  expect(await page.evaluate(() => window.questions[0].body.messages[0].content)).toContain('"progress"')
  await reply(page, 'Private progress')
  await expect(page.locator('.guideLog')).toContainText('Private progress')
  await ask(page, 'More', 1)
  const other = await context.newPage()
  await other.goto('/')
  await other.evaluate(() => localStorage.setItem('speakly-guide-share-plan', 'off'))
  await expect(consent).not.toBeChecked()
  await aborted(page)
  await reply(page, 'Late progress')
  await expect(page.locator('.guideLog')).not.toContainText('progress')
  await ask(page, 'Generic question', 2)
  const messages = await page.evaluate(() => window.questions.at(-1).body.messages)
  expect(messages).toHaveLength(2)
  expect(JSON.stringify(messages)).not.toMatch(/Private progress|Late progress|streakDays|savedSentences/)
})

test('blocked consent storage still permits generic help but no progress', async ({ page }) => {
  await page.addInitScript(() => {
    for (const method of ['getItem', 'setItem']) {
      const original = Storage.prototype[method]
      Storage.prototype[method] = function (key, ...args) {
        if (key === 'speakly-guide-share-plan') throw new Error('No storage')
        return original.call(this, key, ...args)
      }
    }
  })
  await openOnlineGuide(page)
  const consent = page.locator('.guideProgressConsent input')
  await consent.click()
  await expect(consent).not.toBeChecked()
  await ask(page)
  const message = await page.evaluate(() => window.questions[0].body.messages[0].content)
  expect(message).not.toMatch(/streakDays|savedSentences/)
  await reply(page, 'Generic answer')
  await expect(page.locator('.guideLog')).toContainText('Generic answer')
})

test('the live guide prioritises interview notes, card grades and sentence completion', async ({page}) => {
  await page.addInitScript(() => {
    localStorage.setItem('speakly-ui-language', 'en')
    localStorage.setItem('speakly-stars', '["0-0"]')
    localStorage.setItem('speakly-guide-share-plan', 'on')
  })
  const main = page.locator('main')
  await page.goto('/#phong-van')
  const skip = button(main, 'Skip')
  await skip.click()
  await skip.click()
  await button(main, 'Type your answer').click()
  await page.locator('.answer textarea').fill('An example answer.')
  await button(page, 'Speakly assistant').click()
  const intro = page.locator('.guideIntro')
  await expect(intro).toContainText('View summary')
  await button(main, 'View summary').click()
  await expect(intro).toContainText('Download notes')
  await expect(intro).not.toContainText('Review saved sentences')
  await button(page, 'Close assistant').click()
  await page.goto('/#flashcard')
  await button(main, 'Flip to reveal answer').click()
  await button(page, 'Speakly assistant').click()
  await expect(intro).toContainText('Study again')
  await expect(intro).toContainText('Very easy')
  await button(page, 'Close assistant').click()
  await page.goto('/#on-tap')
  await button(main, 'Reveal answer').click()
  await button(page, 'Speakly assistant').click()
  await expect(intro).toContainText('Hard')
  await main.getByRole('button', { name: /^Good/ }).click()
  await expect(intro).toContainText('review session is complete')
})

test('Offline Guide explains its scope on mobile and still points to a control', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 730 })
  await page.goto('/#phong-van')
  await button(page, /^Trợ lý(?: ảo)? Speakly$/).click()
  const input = page.getByLabel('Hỏi trợ lý')
  await input.fill('âm th')
  await input.press('Enter')
  const answers = page.locator('.guideLine.assistant')
  await expect(answers).toHaveCount(1)
  await expect(answers).toContainText('Cần AI để trả lời câu này')
  await expect(answers).toContainText('Sổ tay trên máy')
  await expect(answers).not.toContainText(/ship|sheep|Bối cảnh phỏng vấn/)
  await input.fill('Cách tập theo mô tả công việc?')
  await button(page, 'Gửi câu hỏi').click()
  await expect(answers.last()).toContainText('Bối cảnh phỏng vấn')
  await button(page, 'Thiết lập phỏng vấn').click()
  await expect(page.locator('.interviewConfig.guided')).toBeVisible()
})

test('a blank Groq response falls back once; a later English answer comes from Qwen', async ({ page }) => {
  await openOnlineGuide(page)
  await page.locator('.uiLanguagePicker').selectOption('en')
  await ask(page, 'How can I improve my English listening?')
  const messages = await page.evaluate(() => window.questions[0].body.messages)
  expect(messages).toHaveLength(2)
  expect(messages[0].content).toContain('Interface language: English.')
  expect(messages[0].content).not.toMatch(/streakDays|savedSentences|recordedSentences|"progress"|Import subtitles/)
  await reply(page, '   ')
  const answers = page.locator('.guideLine.assistant')
  await expect(answers).toHaveCount(1)
  await expect(answers).toContainText('transcript')
  await expect(answers).toContainText('Offline handbook')
  await ask(page, 'How do I learn English as a beginner?', 1)
  await reply(page, 'Practise a short greeting every morning.')
  await expect(answers).toHaveCount(2)
  await expect(answers.last()).toHaveText('Practise a short greeting every morning.')
})

test('a stuck transport unlocks Guide; neither late data nor a duplicate submit adds an answer', async ({ page }) => {
  await page.clock.install()
  await openOnlineGuide(page)
  await ask(page, 'Phương pháp học tiếng Anh cho người mất gốc?')
  await page.locator('.guideForm input').fill('Second submit')
  await page.locator('.guideForm').evaluate(form => form.requestSubmit())
  expect(await page.evaluate(() => window.questions.length)).toBe(1)
  await page.clock.fastForward(12_000)
  await aborted(page)
  const answers = page.locator('.guideLine.assistant')
  await expect(answers).toHaveCount(1)
  await expect(answers).toContainText('I like')
  await ask(page, 'Cách học tiếng Anh giao tiếp?', 1)
  await page.evaluate(() => window.questions[0].reply('Stale answer'))
  await reply(page, 'Tự đặt và trả lời một câu hỏi.')
  await expect(answers).toHaveCount(2)
  await expect(answers.last()).toHaveText('Tự đặt và trả lời một câu hỏi.')
  await expect(page.locator('.guideLog')).not.toContainText('Stale answer')
})

test('rate limiting still gives useful exercises and respects Groq cooldown', async ({ page }) => {
  await openOnlineGuide(page, '#phong-van')
  await ask(page, 'Có phương pháp học tập tiếng Anh nào cho người Việt không?')
  await page.evaluate(() => window.questions[0].throttle())
  const answers = page.locator('.guideLine.assistant')
  await expect(answers).toContainText('Can I have')
  await expect(answers).toContainText('30 giây')
  await page.getByLabel('Hỏi trợ lý').fill('Tôi muốn luyện nghe')
  await button(page, 'Gửi câu hỏi').click()
  await expect(answers).toHaveCount(2)
  await expect(answers.last()).toContainText('không nhìn lời')
  expect(await page.evaluate(() => window.questions.length)).toBe(1)
})
