import { expect, test } from '@playwright/test'
import { seedNewcomer } from './helpers/seed.js'

const button = (page, name) => page.getByRole('button', { name, exact: true })
const cafe = 'Could I get an iced latte, please?'

for (const [width, height] of [[375, 667], [402, 874], [440, 956]]) {
  test('the café, translation, sample and mic fit above the dock at ' + width, async ({ page }) => {
    await page.setViewportSize({ width, height })
    await page.goto('/')
    await expect(page.getByRole('main')).toHaveAttribute('data-user-state', 'new')
    await expect(page.locator('[data-resume-bar]')).toHaveCount(0)
    const toolbar = page.locator('.speakingActions')
    await expect(toolbar.getByRole('button')).toHaveText(['Chọn chủ đề', 'Công cụ'])
    await expect(button(page, 'Tạo bài luyện với AI')).toHaveCount(0)
    const sample = button(page, 'Nghe mẫu')
    const mic = button(page, 'Ghi âm')
    await page.evaluate(() => document.fonts.ready)
    const dock = await page.locator('.primaryNav').boundingBox()
    for (const control of [page.getByRole('heading', { name: cafe }), page.locator('main .translation').first(), sample, mic]) {
      const bounds = await control.boundingBox()
      expect(bounds.y).toBeGreaterThanOrEqual(0)
      expect(bounds.y + bounds.height).toBeLessThanOrEqual(dock.y + 1)
    }
  })
}

test('mobile tools can be reached in English with keyboard focus restored', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  await page.goto('/')
  await page.getByRole('combobox', { name: 'Ngôn ngữ giao diện' }).selectOption('en')
  const toggle = button(page, 'Tools')
  await toggle.focus()
  await toggle.press('Enter')
  const group = page.getByRole('group', { name: 'Speaking tools' })
  await expect(group.getByRole('button')).toHaveCount(3)
  const youtube = button(group, 'YouTube')
  await youtube.click()
  await expect(page.getByRole('dialog')).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(youtube).toBeFocused()
  await page.keyboard.press('Escape')
  await expect(toggle).toBeFocused()
  await expect(toggle).toHaveAttribute('aria-expanded', 'false')
  await expect(group).toHaveCount(0)
})

test('denying mic does not prompt again or prevent the second sentence', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  await page.addInitScript(() => {
    window.micCalls = 0
    navigator.mediaDevices.getUserMedia = async () => {
      window.micCalls++
      throw new DOMException('Denied', 'NotAllowedError')
    }
  })
  await page.goto('/')
  await expect(page.getByRole('heading', { name: cafe })).toBeVisible()
  await button(page, 'Nghe mẫu').click()
  expect(await page.evaluate(() => window.micCalls)).toBe(0)
  await button(page, 'Ghi âm').click()
  await expect(page.getByRole('alert')).toContainText('Chưa có quyền dùng micrô')
  await expect(page.getByLabel('Dùng tệp ghi âm', { exact: true })).toBeEnabled()
  await button(page, 'Câu tiếp').click()
  await expect(page.getByText('Câu 2/8', { exact: true })).toBeVisible()
  expect(await page.evaluate(() => window.micCalls)).toBe(1)
})

test('a returning session retains its direct resume alongside the compact mobile tools', async ({ page }) => {
  await page.setViewportSize({ width: 402, height: 874 })
  await seedNewcomer(page, 'returning')
  await page.goto('/')
  await expect(page.locator('[data-resume-bar]')).toHaveAttribute('data-kind', 'routine')
  await button(page, 'Công cụ').click()
  await expect(page.getByRole('group', { name: 'Công cụ luyện nói' }).getByRole('button', { name: /Câu đã lưu/ })).toBeVisible()
  await button(page, 'Công cụ').click()
  await button(page, 'Tiếp tục buổi 5 phút · Bước 3/4').click()
  await expect(page).toHaveURL(/#nam-phut$/)
})

// Playwright launches Chromium with its synthetic media stream; this exercises
// the app's actual capture/replay pipeline without accessing a person's mic.
test('a first visit can listen, record, stop, replay and reach sentence two on a short phone', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  const uploads = []
  page.on('request', request => { if (request.method() === 'POST') uploads.push(new URL(request.url()).pathname) })
  await page.goto('/')
  const sampleAsset = page.waitForResponse(response => new URL(response.url()).pathname === '/audio/0-0.mp3' && response.ok())
  await button(page, 'Nghe mẫu').click()
  await sampleAsset
  const mic = button(page, 'Ghi âm')
  await expect(mic).toHaveAttribute('data-primary', 'true')
  async function checkTarget(control) {
    const dock = await page.locator('.primaryNav').boundingBox()
    const box = await control.boundingBox()
    expect(box.y).toBeGreaterThanOrEqual(0)
    expect(box.y + box.height).toBeLessThanOrEqual(dock.y + 1)
    expect(Math.min(box.width, box.height)).toBeGreaterThanOrEqual(44)
    expect(await control.evaluate(el => {
      const { x, y, width, height } = el.getBoundingClientRect()
      return el.contains(document.elementFromPoint(x + width / 2, y + height / 2))
    })).toBe(true)
  }
  await checkTarget(mic)
  await mic.click()
  const stop = button(page, 'Dừng ghi âm')
  await expect(stop).toHaveAttribute('data-primary', 'true')
  await checkTarget(stop)
  await expect(page.getByRole('main')).toContainText(/0:0[1-9] \/ 0:45/)
  await stop.click()
  const replay = button(page, 'Nghe lại')
  await expect(replay).toHaveAttribute('data-primary', 'true')
  await replay.click()
  const next = button(page, 'Câu tiếp')
  await expect(next).toHaveAttribute('data-primary', 'true')
  await next.click()
  await expect(page.getByText('Câu 2/8', { exact: true })).toBeVisible()
  expect(uploads).toEqual([])
})

test('a same-tab dictation review link and browser Back reveal the queue, not the page top', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  await page.goto('/#nghe-chep')
  const heading = page.getByRole('heading', { name: 'Ôn lỗi nghe chép' })
  const answer = page.getByRole('textbox', { name: 'Bản chép của bạn' })
  await answer.fill('Keep my draft')
  async function expectQueue() {
    await expect(heading).toBeFocused()
    await expect(heading).toBeInViewport({ ratio: 1 })
    await expect(answer).toHaveValue('Keep my draft')
  }
  await page.evaluate(() => { location.hash = '#nghe-chep/on-loi' })
  await expectQueue()
  await page.evaluate(() => { location.hash = '#nghe-chep' })
  await expect(page.getByRole('main')).toBeFocused()
  await expect.poll(() => page.evaluate(() => scrollY)).toBe(0)
  await page.goBack()
  await expectQueue()
  await button(page, 'Hôm nay').click()
  await page.goBack()
  await expect(heading).toBeFocused()
  await expect(heading).toBeInViewport({ ratio: 1 })
})

test('recording closes previously opened mobile tools and keeps Stop reachable', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  await page.goto('/')
  const toggle = button(page, 'Công cụ')
  await toggle.click()
  await expect(toggle).toHaveAttribute('aria-expanded', 'true')
  const mic = button(page, 'Ghi âm')
  await mic.evaluate(el => el.scrollIntoView({ block: 'center' }))
  await mic.click()
  const stop = button(page, 'Dừng ghi âm')
  await expect(stop).toBeVisible()
  await expect(toggle).toHaveAttribute('aria-expanded', 'false')
  const box = await stop.boundingBox()
  expect(box.y).toBeGreaterThanOrEqual(0)
  expect(box.y + box.height).toBeLessThanOrEqual((await page.locator('.primaryNav').boundingBox()).y)
  await stop.click()
  await expect(stop).toHaveCount(0)
})
