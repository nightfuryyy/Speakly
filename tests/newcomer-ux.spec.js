import { expect, test } from '@playwright/test'
import { wav } from '../src/audio.js'
import { seedNewcomer } from './helpers/seed.js'

const button = (page, name) => page.getByRole('button', { name, exact: true })

async function uploadRecording(page) {
  const tone = Float32Array.from({ length: 8000 }, (_, i) => Math.sin(i * 0.1) * 0.1)
  const buffer = Buffer.from(await wav([tone], 16000).arrayBuffer())
  await page.getByLabel('Dùng tệp ghi âm', { exact: true }).setInputFiles({
    name: 'practice.wav', mimeType: 'audio/wav', buffer,
  })
}

test('offline practice offers local word comparison, not a key prompt or audio score', async ({ page }) => {
  const uploads = []
  page.on('request', req => { if (req.method() === 'POST') uploads.push(req.url()) })
  await page.goto('/')
  await uploadRecording(page)
  const panel = page.getByRole('region', { name: 'Tự so sánh' })
  await expect(panel).toContainText('Câu mẫu: Could I get an iced latte, please?')
  await expect(button(page, 'Cài đặt AI để nhận xét')).toHaveCount(0)
  await panel.getByText('Đối chiếu từng từ').click()
  const draft = panel.getByRole('textbox')
  await draft.fill('Could I get a hot latte please')
  await expect(panel.getByRole('status')).toContainText('iced')
  await expect(panel.getByRole('status')).toContainText('hot')
  await draft.fill('could I get an iced latte please')
  await expect(panel.getByRole('status')).toHaveText('Khớp với đáp án mẫu.')
  await expect(panel).toContainText('không chấm phát âm')
  expect(uploads).toEqual([])
  expect(await page.evaluate(() => JSON.stringify(localStorage))).not.toContain('iced latte')
})

test('speaking stays at sentence 3 on three reloads, even without history.state', async ({ page }) => {
  await page.goto('/')
  await button(page, 'Câu tiếp').click()
  await button(page, 'Câu tiếp').click()
  const number = page.getByText('Câu 3/8', { exact: true })
  await expect(number).toBeVisible()
  for (let i = 0; i < 3; i++) {
    if (i === 1) await page.evaluate(() => history.replaceState(null, ''))
    await page.reload()
    await expect(number).toBeVisible()
    await expect(page.getByRole('heading', { name: 'A medium, please.' })).toBeVisible()
  }
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('speakly-lesson-position'))))
    .toEqual({ id: 'topic:topic-0', line: 2 })
})

const steps = page => page.getByRole('list', { name: 'Các bước luyện nói' })
const resume = page => page.locator('[data-resume-bar]')
const main = page => page.getByRole('main')

for (const [width, height] of [[1440, 900], [390, 844], [375, 667]]) {
  for (const state of ['new', 'returning']) {
    test(state + ' first screen at ' + width + '×' + height, async ({ page }) => {
      await page.setViewportSize({ width, height })
      await seedNewcomer(page, state)
      await page.goto('/')
      await expect(main(page)).toHaveAttribute('data-user-state', state)
      if (state === 'new') {
        await expect(resume(page)).toHaveCount(0)
        await expect(button(page, 'Nhận diện trực tiếp · Google')).toHaveCount(0)
        await expect(page.getByText('0 ngày', { exact: true })).toHaveCount(0)
        await expect(steps(page)).toHaveAttribute('data-collapsed', 'false')
      } else {
        await expect(resume(page)).toHaveAttribute('data-kind', 'routine')
        await expect(resume(page)).toContainText('Bước 3/4')
        expect((await resume(page).boundingBox()).height).toBe(48)
      }
      await page.evaluate(() => document.fonts.ready)
      expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(width)
      const maxY = width <= 650 ? (await page.locator('.primaryNav').boundingBox()).y : height
      const controls = [button(page, 'Nghe mẫu'), main(page).getByRole('heading', { level: 3 }), button(page, 'Ghi âm')]
      for (const control of controls) {
        await expect(control).toBeVisible()
        const box = await control.boundingBox()
        expect(box.y).toBeGreaterThanOrEqual(0)
        expect(box.y + box.height).toBeLessThanOrEqual(maxY + 1)
      }
    })
  }
}

test('listening, recording and replay move the single primary action through the exercise', async ({ page }) => {
  await page.addInitScript(() => {
    HTMLMediaElement.prototype.play = async function () {
      queueMicrotask(() => this.dispatchEvent(new Event('ended')))
    }
  })
  await page.goto('/')
  async function stage(index, action) {
    await expect(steps(page).getByRole('listitem').nth(index)).toHaveAttribute('aria-current', 'step')
    await expect(steps(page).locator('[aria-current="step"]')).toHaveCount(1)
    await expect(main(page).locator('[data-primary="true"]')).toHaveCount(1)
    await expect(button(page, action)).toHaveAttribute('data-primary', 'true')
  }
  await stage(0, 'Nghe mẫu')
  await button(page, 'Nghe mẫu').click()
  await stage(1, 'Ghi âm')
  expect(await button(page, 'Ghi âm').evaluate(el => getComputedStyle(el).animationIterationCount)).toBe('2')
  await page.emulateMedia({ reducedMotion: 'reduce' })
  expect(await button(page, 'Ghi âm').evaluate(el => getComputedStyle(el).animationName)).toBe('none')
  await uploadRecording(page)
  await stage(2, 'Nghe lại')
  await button(page, 'Nghe lại').click()
  await stage(2, 'Câu tiếp')
  await button(page, 'Câu tiếp').click()
  await stage(0, 'Nghe mẫu')
  await expect(steps(page)).toHaveAttribute('data-collapsed', 'true')
})

test('the compact speaking instructions can be expanded across reloads', async ({ page }) => {
  await seedNewcomer(page, 'new', { 'speakly-stats': { days: {}, done: ['0-0'] } })
  await page.goto('/')
  await expect(steps(page)).toHaveAttribute('data-collapsed', 'true')
  await expect(resume(page)).toHaveAttribute('data-kind', 'position')
  await expect(resume(page)).toContainText('Tiếp tục: Tại quán cà phê · Câu 1/8')
  await expect(button(page, 'Luyện 5 phút')).toHaveCount(1)
  const help = button(page, 'Mở hướng dẫn luyện nói')
  await expect(help).toHaveText('?')
  await help.click()
  await expect(steps(page)).toHaveAttribute('data-collapsed', 'false')
  await page.reload()
  await expect(steps(page)).toHaveAttribute('data-collapsed', 'false')
  await button(page, 'Thu gọn hướng dẫn luyện nói').click()
  await expect(steps(page)).toHaveAttribute('data-collapsed', 'true')
})

test('routine has priority, resumes a lesson-level ID at its actual step and keeps due items reachable', async ({ page }) => {
  await seedNewcomer(page, 'returning', {
    'speakly-five-minute': { active: { id: 'work0', step: 2, hints: 0 }, reviews: { 'work0#1': '2020-01-01' } },
  })
  await page.goto('/')
  await expect(resume(page)).toHaveAttribute('data-kind', 'routine')
  await button(resume(page), '3 mục cần ôn').click()
  await expect(button(resume(page), '2 câu ôn')).toBeVisible()
  await expect(button(resume(page), 'Lộ trình 5 phút')).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(button(resume(page), '3 mục cần ôn')).toBeFocused()
  await button(resume(page), 'Tiếp tục buổi 5 phút · Bước 3/4').click()
  await expect(page).toHaveURL(/#nam-phut$/)
  await expect(main(page)).toContainText('Bước 3/4')
  await expect(main(page)).toContainText('What does a typical day at work look like for you?')
})

test('saved reviews route through the due list, then appear under tomorrow, not today', async ({ page }) => {
  await seedNewcomer(page, 'new', { 'speakly-stars': ['0-0'] })
  await page.goto('/')
  await expect(resume(page)).toHaveAttribute('data-kind', 'due')
  await button(resume(page), '1 mục cần ôn').click()
  await button(resume(page), '1 câu ôn').click()
  await expect(page).toHaveURL(/#on-tap$/)
  await button(page, 'Xem đáp án').click()
  await page.getByRole('button', { name: /^Vừa/ }).click()
  await button(page, 'Về Luyện nói').click()
  await expect(resume(page)).toHaveAttribute('data-kind', 'position')
  await expect(resume(page)).toContainText('Ngày mai: 1 câu ôn')
  await expect(resume(page)).not.toContainText('đến hạn')
})

for (const [key, progress] of [
  ['speakly-flashcards', { cards: [{ id: 'one', front: 'Hello', back: 'Chào' }], schedule: {} }],
  ['speakly-dictation', [{ score: 81, dialogue: false }]],
  ['speakly-stats', { days: { '2020-1-1': 1 }, done: [] }],
]) {
  test(key + ' alone counts as a returning learner', async ({ page }) => {
    await seedNewcomer(page, 'new', { [key]: progress })
    await page.goto('/')
    await expect(main(page)).toHaveAttribute('data-user-state', 'returning')
    await expect(resume(page)).toHaveAttribute('data-kind', 'position')
  })
}

test('desktop shortcuts play, stop, navigate, save and toggle the recorder without scrolling', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 })
  await page.addInitScript(() => {
    HTMLMediaElement.prototype.play = async () => {}
  })
  await page.goto('/')
  await expect(button(page, 'Nghe mẫu')).toHaveAttribute('aria-keyshortcuts', 'Space')
  await page.keyboard.press('Space')
  await expect(button(page, 'Dừng phát')).toBeVisible()
  await page.keyboard.press('Space')
  await expect(button(page, 'Nghe mẫu')).toBeVisible()
  expect(await page.evaluate(() => window.scrollY)).toBe(0)
  await page.keyboard.press('ArrowLeft')
  await expect(main(page)).toContainText('Câu 1/8')
  await page.keyboard.press('ArrowRight')
  await expect(main(page)).toContainText('Câu 2/8')
  await page.keyboard.press('s')
  await expect(button(page, 'Đã lưu')).toHaveAttribute('aria-pressed', 'true')
  await page.keyboard.press('ArrowLeft')
  await expect(main(page)).toContainText('Câu 1/8')
  await page.keyboard.press('r')
  await expect(button(page, 'Dừng ghi âm')).toHaveAttribute('data-primary', 'true')
  await expect(main(page)).toContainText('0:01 / 0:45')
  await page.keyboard.press('r')
  await expect(button(page, 'Nghe lại')).toBeVisible()
})

test('shortcuts ignore editing, dialogs and narrow viewports', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 })
  await page.goto('/')
  const keys = async () => {
    for (const key of ['s', 'Space', 'r', 'ArrowRight']) await page.keyboard.press(key)
  }
  await button(page, 'Cài đặt AI').click()
  const dialog = page.getByRole('dialog')
  await button(dialog, 'Đóng').focus()
  for (const key of ['s', 'r', 'ArrowRight']) await page.keyboard.press(key)
  await page.keyboard.press('Escape')
  await expect(main(page)).toHaveAttribute('data-user-state', 'new')
  await expect(button(page, 'Ghi âm')).toBeVisible()
  await expect(main(page)).toContainText('Câu 1/8')
  await page.setViewportSize({ width: 390, height: 844 })
  await main(page).focus()
  await keys()
  await expect(main(page)).toHaveAttribute('data-user-state', 'new')
  await expect(button(page, 'Ghi âm')).toBeVisible()
  await expect(main(page)).toContainText('Câu 1/8')
  await page.setViewportSize({ width: 1440, height: 900 })
  await uploadRecording(page)
  await page.getByText('Đối chiếu từng từ', { exact: true }).click()
  const input = main(page).getByRole('textbox')
  await input.focus()
  await keys()
  await expect(input).toHaveValue('s r')
  await expect(button(page, 'Lưu câu')).toHaveAttribute('aria-pressed', 'false')
  await expect(button(page, 'Nghe lại')).toBeVisible()
})

test('a two-line topic and translation still leave the sample within a short screen', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  await seedNewcomer(page, 'returning', { 'speakly-lesson-position': { id: 'topic:topic-13', line: 4 } })
  await page.goto('/')
  await expect(main(page).getByRole('heading', { name: 'We could split the cost of a cabin.' })).toBeVisible()
  await page.evaluate(() => document.fonts.ready)
  const sample = await button(page, 'Nghe mẫu').boundingBox()
  expect(sample.y + sample.height).toBeLessThanOrEqual(667)
})

test('a scheduled five-minute review stays visible after clearing the active routine', async ({ page }) => {
  await seedNewcomer(page, 'new', {
    'speakly-five-minute': { active: null, reviews: { 'scene-bus': '2020-01-01' }, intervals: {} },
  })
  await page.goto('/')
  await button(resume(page), '1 mục cần ôn').click()
  await button(resume(page), 'Lộ trình 5 phút').click()
  await expect(main(page)).toContainText('Thử nhớ lại')
})
