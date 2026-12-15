import { test, expect } from '@playwright/test'
import { topics } from '../src/lessons.js'
import { passages, readingCheck } from '../src/passages.js'
import { studyLessons, studySupport } from '../src/studyLessons.js'
import { situations } from '../src/situations.js'

const click = (page, name) => page.getByRole('button', { name, exact: true }).click()
const fits = async page =>
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)

test.beforeEach(async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 })
  await page.addInitScript(() => {
    window.spoken = []
    Object.defineProperty(window, 'speechSynthesis', {
      value: {
        cancel() {},
        getVoices: () => [],
        speak(sample) {
          window.spoken.push(sample.text)
          queueMicrotask(() => sample.onend?.())
        },
      },
    })
    window.SpeechSynthesisUtterance = class {
      constructor(text) { this.text = text }
    }
  })
})

test('phone: new topics play locally, preserve bookmarks and provide all six dialogue hints', async ({ page }) => {
  const requests = []
  page.on('request', request => {
    if (request.method() !== 'GET' || request.url().includes('/audio/')) requests.push(request.url())
  })
  await page.goto('/')
  await click(page, 'Lưu câu')
  await click(page, 'Chọn chủ đề')
  await page.getByRole('dialog').getByText(topics[21].name).click()
  await expect(page.locator('.exercise h3')).toHaveText(topics[21].lines[0][0])
  await click(page, 'Câu tiếp')
  await click(page, 'Nghe mẫu')
  expect(await page.evaluate(() => window.spoken)).toEqual([topics[21].lines[1][0]])
  await click(page, 'Lưu câu')
  await page.reload()
  await expect(page.locator('.exercise h3')).toHaveText(topics[21].lines[1][0])
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('speakly-stars')))).toEqual(['21-1', '0-0'])
  await fits(page)
  await page.goto('/#hoi-thoai')
  await click(page, 'Chọn chủ đề')
  const topic = topics[19]
  await page.getByRole('dialog').getByText(topic.name).click()
  for (const [i, question] of topic.questions.entries()) {
    if (i > 0) await click(page, 'Lượt tiếp')
    await expect(page.locator('.exercise h3')).toHaveText(question.en)
    await click(page, 'Gợi ý trả lời')
    await expect(page.locator('.prompt')).toContainText(topic.lines[question.hint][0])
  }
  await fits(page)
  expect(requests).toEqual([])
})

test('phone: A1 filters, model translation, optional answer starter and completion', async ({ page }) => {
  await page.goto('/#kho-bai-noi')
  await page.getByLabel('Trình độ bài nói').selectOption('A1')
  await page.getByLabel('Chủ đề bài nói').selectOption('Đời sống')
  await page.getByLabel('Tìm bài nói').fill('thu cung')
  const card = page.locator('.lessonGrid article')
  await expect(card).toHaveCount(1)
  const item = studyLessons[10]
  const help = studySupport(item, 10)
  await expect(card).toContainText(item.title)
  await fits(page)
  await click(card, 'Shadowing')
  const aid = page.locator('.lessonAid')
  await expect(page.locator('.studyLine')).toHaveText(item.text)
  await expect(aid.locator('p')).toBeHidden()
  await aid.locator('summary').click()
  await expect(aid.locator('p')).toHaveText(help.text)
  await click(page, 'Luyện trả lời')
  await expect(page.locator('.studyLine')).toHaveText(item.question)
  await expect(aid).not.toHaveAttribute('open', '')
  await aid.locator('summary').click()
  await expect(aid).toContainText(help.starter)
  await fits(page)
  await click(page, 'Hoàn tất bài')
  await expect(card).toContainText(item.title)
  await page.reload()
  await expect(page.getByLabel('Trình độ bài nói')).toHaveValue('A1')
  await expect(card.getByLabel('Đã hoàn tất')).toBeVisible()
})

test('phone: reading checks, device sample, Pronunciada entry and custom text isolation', async ({ page }) => {
  await page.goto('/#luyen-doc')
  const check = page.locator('.readingCheck')
  await expect(check).toContainText(readingCheck(passages[0], 0).question)
  const article = passages[15]
  const hints = readingCheck(article, 15)
  await page.getByLabel('Chọn bài đọc').selectOption('15')
  await expect(check).toContainText(hints.question)
  await expect(check.getByText(hints.answer)).toBeHidden()
  await check.locator('summary').click()
  await expect(check.getByText(hints.answer)).toBeVisible()
  await expect(check).toContainText(hints.task)
  await fits(page)
  await click(page, 'Từng câu')
  await expect(check).toHaveCount(0)
  await click(page, 'Nghe mẫu')
  expect(await page.evaluate(() => window.spoken)).toEqual([article.lines[0]])
  await expect(page.locator('.pronunciationPanel')).toContainText('Ghi âm hoặc chọn tệp')
  await page.getByLabel('Văn bản riêng').fill('A private sentence.')
  await click(page, 'Dùng đoạn này')
  await expect(check).toHaveCount(0)
})

test('phone: 5-minute challenge, last lesson and English option keep their identity', async ({ page }) => {
  await page.goto('/#nam-phut')
  const scene = situations.find(s => s.id === 'scene-launch')
  await page.getByLabel('Chọn bài luyện 5 phút').selectOption(scene.id)
  await click(page, 'Nghe mẫu')
  expect(await page.evaluate(() => window.spoken)).toEqual([scene.line])
  await click(page, 'Sang bước ghi âm')
  await page.reload()
  await expect(page.locator('.fiveMinuteTip')).toHaveText(scene.tip)
  await fits(page)
  await page.goto('/#tai-lieu')
  await page.getByLabel('Chọn bài từ tài liệu').selectOption('23')
  await expect(page.locator('.studyLine')).toContainText('make up the difference')
  await page.getByLabel('Ngôn ngữ giao diện').selectOption('en')
  await expect(page.locator('.readingHero')).toContainText('Choosing a route for a group')
  await fits(page)
})
