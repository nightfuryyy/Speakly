import { test, expect } from '@playwright/test'
import { topics } from '../src/lessons.js'
import { readFileSync } from 'node:fs'
import { recordedTopics, topicAudio } from '../src/topicAudio.js'
const totalLines = topics.reduce((sum, topic) => sum + topic.lines.length, 0)
const button = (page, name) => page.getByRole('button', { name, exact: true })
const click = (page, name) => button(page, name).click()
const feedback = {
  focus: 'iced',
  transcript: 'Could I get an ice latte?',
  pronunciation: 'Chú ý /t/ ở cuối iced.',
  usage: 'Dùng iced để miêu tả latte.',
  suggestion: 'An iced latte, please.',
  reply: 'Would you like milk?',
  translation: 'Bạn có muốn thêm sữa?',
  hint: 'Yes, please.',
}

test('all prompts have translations and use recorded samples or device speech', () => {
  expect(topics.length).toBeGreaterThan(recordedTopics)
  topics.forEach(({ questions, lines }, i) => {
    expect(lines).toHaveLength(8)
    expect(questions.length).toBeGreaterThanOrEqual(3)
    lines.forEach((l, j) => {
      expect(l).toHaveLength(4)
      expect(l.every(Boolean)).toBeTruthy()
      const audio = topicAudio(i + '-' + j)
      if (i < recordedTopics) expect(readFileSync('public' + audio).length).toBeGreaterThan(4000)
      else expect(audio).toBeNull()
    })
    questions.forEach(({ en, vi, hint }, j) => {
      expect(en && vi && lines[hint]?.[0]).toBeTruthy()
      const audio = topicAudio(i + '-q' + j)
      if (i < recordedTopics) expect(readFileSync('public' + audio).length).toBeGreaterThan(4000)
      else expect(audio).toBeNull()
    })
  })
})
test('navigation, bookmarking, progress and replay', async ({ page }) => {
  await page.goto('/')
  await page.getByLabel('Tốc độ nghe').selectOption('0.75')
  await click(page, 'Nghe mẫu')
  await expect(button(page, 'Dừng phát')).toBeVisible()
  await click(page, 'Dừng phát')
  await click(page, 'Nghe từ iced')
  await expect(page.locator('.sounding')).toHaveText('iced')
  await click(page, 'Lưu câu')
  await click(page, 'Câu tiếp')
  await expect(page.getByRole('heading', { name: 'What sizes do you have?' })).toBeVisible()
  await page.reload()
  await page.getByRole('button', { name: /^Câu đã lưu/ }).click()
  await expect(page.getByRole('dialog')).toContainText('iced latte')
  await page.locator('.book button').first().click()
  await click(page, 'Tất cả')
  await page.getByText('Làm quen', { exact: true }).click()
  await expect(page.locator('h3')).toContainText('meet you')
  await click(page, 'Tiến độ')
  await expect(page.locator('.stats')).toContainText('0/' + totalLines)
  await page.getByText('Tại nhà hàng').click()
  await expect(page.locator('h3')).toContainText('table for two')
})
test('Gemini audio requires confirmation, WAV uploaded only on request', async ({ page }) => {
  const requests = []
  await page.route('https://generativelanguage.googleapis.com/**', async (route) => {
    if (route.request().url().endsWith('interactions')) {
      const body = route.request().postDataJSON()
      expect(body.model).toBe('gemini-transcribe-1')
      expect(body.input).toHaveLength(1)
      expect(body.input[0].type).toBe('audio')
      expect(Buffer.from(body.input[0].data, 'base64').subarray(0, 4).toString()).toBe('RIFF')
      return route.fulfill({
        json: { steps: [{ content: [{ text: 'Could I get an iced latte please' }] }] },
      })
    }
    requests.push(route.request().postDataJSON())
    await route.fulfill({
      json: { candidates: [{ content: { parts: [{ text: JSON.stringify(feedback) }] } }] },
    })
  })
  await page.goto('/')
  await click(page, 'Ghi âm')
  await expect(button(page, 'Dừng ghi âm')).toBeVisible()
  await page.waitForTimeout(1250)
  await click(page, 'Dừng ghi âm')
  await click(page, 'Nghe lại')
  await expect(page.getByRole('region', { name: 'Tự so sánh' })).toBeVisible()
  await click(page, 'Cài đặt AI')
  await page.locator('#key').fill('AQ.testOnly')
  await click(page, 'Lưu cài đặt')
  await expect(page.getByRole('dialog')).toBeVisible()
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(page, 'Lưu cài đặt')
  expect(requests).toHaveLength(0)
  await click(page, 'Nhận xét với Gemini')
  await expect(page.locator('.result')).toContainText(feedback.pronunciation)
  await click(page, 'Luyện từ “iced”')
  const sound = requests[0].contents[0].parts[1].inlineData
  expect(sound.mimeType).toBe('audio/wav')
  expect(Buffer.from(sound.data, 'base64').subarray(0, 4).toString()).toBe('RIFF')
  await click(page, 'Ghi lại')
  await page.reload()
  await click(page, 'Cài đặt AI')
  await expect(page.locator('#key')).toHaveValue('')
  await click(page, 'Đóng')
  await click(page, 'Tiến độ')
  await expect(page.locator('.stats')).toContainText('1/' + totalLines)
})
test('free router only gets text, handles quota and follows up in context', async ({ page }) => {
  const requests = []
  await page.route('https://openrouter.ai/**', async (route) => {
    requests.push(route.request().postDataJSON())
    if (requests.length === 1) return route.fulfill({ status: 429, json: {} })
    await route.fulfill({ json: { choices: [{ message: { content: JSON.stringify(feedback) } }] } })
  })
  await page.goto('/')
  await click(page, 'Cài đặt AI')
  await click(page, 'OpenRouter Free')
  await page.locator('#key').fill('sk-or-test-router')
  await click(page, 'Lưu cài đặt')
  await click(page, 'Hội thoại')
  await click(page, 'Gợi ý trả lời')
  await expect(page.locator('.prompt')).toContainText('iced latte')
  await click(page, 'Nhập câu trả lời')
  await page.locator('textarea').fill('Latte please')
  await click(page, 'Nhận xét với OpenRouter')
  await expect(page.getByRole('alert')).toContainText('giới hạn miễn phí')
  expect(requests).toHaveLength(1)
  await click(page, 'Nhận xét với OpenRouter')
  await expect(page.locator('.result')).toContainText('Latte please')
  await expect(page.locator('.result')).not.toContainText(feedback.pronunciation)
  expect(requests[1].model).toBe('openrouter/free')
  await click(page, 'Lượt tiếp')
  await expect(page.locator('h3')).toHaveText(feedback.reply)
  await click(page, 'Lịch sử')
  await expect(page.locator('dialog')).toContainText('Latte please')
})
test('mic denied shows Vietnamese guidance', async ({ page }) => {
  await page.addInitScript(() => {
    navigator.mediaDevices.getUserMedia = async () => {
      throw new DOMException('Denied', 'NotAllowedError')
    }
  })
  await page.goto('/')
  await click(page, 'Ghi âm')
  await expect(page.getByRole('alert')).toContainText('quyền dùng micrô')
})
test('responsive styles, topics and saved list on mobile', async ({ page }) => {
  await page.goto('/')
  for (const width of [320, 375, 390, 430, 768, 900, 950, 1280, 1440]) {
    await page.setViewportSize({ width, height: 840 })
    expect(await page.evaluate(() => document.body.scrollWidth)).toBe(width)
    if (width <= 900) {
      await click(page, 'Chọn chủ đề')
      await page.getByRole('dialog').getByText('Công việc').click()
      await expect(page.locator('h3')).toHaveText('Are you free this afternoon?')
    }
  }
})

test('standalone download works without a web server', async ({ page }) => {
  test.skip(!process.env.PORTABLE, 'Run npm run portable first, then use PORTABLE=1')
  page.on('pageerror', (err) => {
    throw err
  })
  await page.route('**/*', (route) =>
    route.request().isNavigationRequest()
      ? route.fulfill({ body: readFileSync('Speakly.html'), contentType: 'text/html; charset=utf-8' })
      : route.abort(),
  )
  await page.goto('http://localhost:3000/Speakly.html')
  await expect(page.locator('h3')).toContainText('iced latte')
  expect(await page.locator('.cafe').evaluate((el) => el.naturalWidth)).toBeGreaterThan(0)
  await click(page, 'Nghe mẫu')
  await expect(button(page, 'Dừng phát')).toBeVisible()
  await click(page, 'Ghi âm')
  await expect(button(page, 'Dừng ghi âm')).toBeVisible()
  await page.waitForTimeout(1250)
  await click(page, 'Dừng ghi âm')
  await expect(button(page, 'Nghe lại')).toBeVisible()
})
