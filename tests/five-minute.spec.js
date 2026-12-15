import { test, expect } from '@playwright/test'

const key = 'speakly-five-minute'
const button = (page, name) => page.getByRole('button', { name, exact: true })
const read = (page) => page.evaluate((key) => JSON.parse(localStorage.getItem(key)), key)
async function resume(page, state) {
  await page.evaluate(([key, state]) => localStorage.setItem(key, JSON.stringify(state)), [key, state])
  await page.reload()
}

test('new lessons start with listening; due reviews hide the model until explicitly revealed', async ({ page }) => {
  await page.setViewportSize({ width: 350, height: 760 })
  await page.goto('/#nam-phut')
  const card = page.getByRole('region', { name: 'Buổi luyện nói 5 phút' })
  const reveal = button(page, 'Xem bài mẫu')
  const play = button(page, 'Nghe mẫu')
  const next = button(page, 'Sang bước ghi âm')
  await expect(play).toBeVisible()
  await expect(card).toContainText('I start my day')
  await expect(reveal).toHaveCount(0)

  const state = {
    active: { id: 'work0#1', step: 4 },
    reviews: { 'work0#1': '2020-01-01', 'work1#0': '2020-01-02' },
    intervals: { 'work0#1': 1, 'work1#0': 3 },
  }
  await resume(page, state)
  await expect(card).toContainText('What does a typical day at work look like for you?')
  await expect(card).not.toContainText('Công việc hiện tại')
  await expect(card).not.toContainText('I start my day')
  await expect(play).toHaveCount(0)
  await expect(next).toHaveCount(0)
  await expect(reveal).toBeInViewport()
  await reveal.press('Enter')
  await expect(card).toContainText('I start my day')
  await expect(play).toBeVisible()
  await expect(next).toBeDisabled()
  expect(await read(page)).toMatchObject({ reviews: state.reviews, intervals: state.intervals })
  await page.reload()
  await expect(play).toBeVisible()
  await expect(reveal).toHaveCount(0)
  await play.click()
  await next.click()
  await expect(card.getByRole('heading')).toHaveText('Ghi âm và sửa')

  // Resume the scheduling step without needing a real recording or an AI service.
  await resume(page, { ...state, active: { id: 'work0#1', step: 3 } })
  await button(page, 'Hẹn ôn sau 3 ngày').click()
  await expect(card).toContainText('Tell me about a difficult choice you made at work.')
  await expect(card).not.toContainText('We had to choose')
  await expect(reveal).toBeVisible()
  await expect(play).toHaveCount(0)
  const saved = await read(page)
  expect(Object.keys(saved.reviews).sort()).toEqual(Object.keys(state.reviews).sort())
  expect(saved.reviews['work1#0']).toEqual('2020-01-02')
  expect(saved.intervals).toEqual({ 'work0#1': 3, 'work1#0': 3 })
})

test('appointment review keeps hints across reload and allows a short interval', async ({ page }) => {
  await page.goto('/#nam-phut')
  await page.getByLabel('Chọn bài luyện 5 phút').selectOption('scene-appointment')
  await expect(page.locator('.studyLine')).toContainText('from three to five')
  const id = 'scene-appointment'
  const state = { active: { id, step: 2 }, reviews: { [id]: '2020-01-01' }, intervals: { [id]: 7 } }
  await resume(page, state)
  await expect(page.locator('.studyLine')).toContainText('Five is fully booked')
  await button(page, 'Gợi ý bằng tiếng Việt').click()
  await button(page, 'Gợi ý mở đầu').click()
  await page.reload()
  await expect(page.locator('.fiveMinuteTip')).toContainText('Would six')
  await button(page, 'Nhập câu trả lời').click()
  await page.getByLabel('Câu trả lời của bạn', {exact: true}).fill('How about six? Could you confirm by text?')
  await button(page, 'Hoàn thành trả lời').click()
  await button(page, 'Hẹn ôn ngày mai').click()
  expect((await read(page)).intervals[id]).toEqual(1)
  await resume(page, { ...state, active: { id, step: 3 } })
  await button(page, 'Chưa nhớ, ôn ngày mai').click()
  expect((await read(page)).intervals[id]).toEqual(1)
})

test('switching situations preserves the current step, hints and review date', async ({page}) => {
  await page.goto('/#nam-phut')
  const state = {
    active: {id: 'scene-appointment', step: 2, hints: 2},
    intervals: {'scene-appointment': 3}, reviews: {'scene-appointment': '2020-01-01'},
  }
  await resume(page, state)
  await page.getByLabel('Chọn bài luyện 5 phút').selectOption('scene-bus')
  await page.reload()
  await page.getByRole('button', {name: /Tiếp tục bài đang dở/}).click()
  await expect(page.locator('.fiveMinuteTip')).toContainText('Would six')
  expect(await read(page)).toMatchObject(state)
})

test('the Guide shortcut follows the five-minute page and switches language with it', async ({ page }) => {
  await page.goto('/#nam-phut')
  await expect(page.locator('.fiveMinuteSteps')).toBeVisible()
  await button(page, /^Trợ lý(?: ảo)? Speakly$/).click()
  await expect(page.locator('.guideState')).toContainText('Buổi 5 phút')
  await button(page, 'Buổi 5 phút có những bước nào?').click()
  const latest = page.locator('.guideLine.assistant').last()
  await expect(latest).toContainText(/Nghe mẫu.*Ghi âm và sửa.*Tự trả lời.*Hẹn ôn lại/)
  await page.locator('.uiLanguagePicker').selectOption('en')
  await expect(page.locator('.guideState')).toContainText('5-minute session')
  await button(page, 'What are the steps in a 5-minute session?').click()
  await expect(latest).toContainText(/Listen to sample.*Record and improve.*Respond on your own.*Schedule review/)
})
