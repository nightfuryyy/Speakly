import { test, expect } from '@playwright/test'
const button = (page, name) => page.getByRole('button', { name, exact: true })

test('sung track, recall, feedback and a reusable card without AI', async ({ page }) => {
  const posts = []
  page.on('request', (request) => {
    if (request.method() === 'POST') posts.push(request.url())
  })
  await page.goto('/')
  await button(page, 'Kho bài').click()
  await button(page, 'Bài hát').click()
  await expect(page).toHaveURL(/#bai-hat$/)
  await button(page, 'Nghe đoạn hát').click()
  await expect(button(page, 'Dừng phát')).toBeVisible()
  await button(page, 'Nghe câu hát 2').click()
  await expect(button(page, 'Dừng dòng 2')).toBeVisible()
  await button(page, 'Tự nhớ').click()
  await expect(button(page, 'Nghe câu hát 2')).toBeVisible()
  const line = page.getByText('How I wonder what you are!', { exact: true })
  await expect(line).not.toBeVisible()
  await button(page, 'Hiện lời dòng 2').click()
  await expect(line).toBeVisible()
  await button(page, 'Điền từ').click()
  await expect(line).not.toBeVisible()
  await button(page, 'wander').click()
  await expect(page.getByText('Chưa đúng, thử lại nhé.')).toBeVisible()
  await button(page, 'wonder').click()
  await button(page, 'star').click()
  await expect(page.getByText('Đã điền đúng 2/2 từ')).toBeVisible()
  await button(page, 'Làm lại').click()
  await expect(page.getByText('Đã điền đúng 0/2 từ')).toBeVisible()
  await button(page, 'Xem lời').click()
  await button(page, 'Tạo flashcard').first().click()
  await button(page, 'Đã thêm vào Thẻ của tôi').click()
  await expect(button(page, 'Thẻ đã có trong bộ')).toBeVisible()
  expect(posts).toEqual([])
})

test('mobile library finds a lyric without accents, then opens the right playable line', async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 740 })
  await page.goto('/#thu-vien')
  await page.getByLabel('Lọc theo nguồn').selectOption('songs')
  await page.getByLabel('Tìm trong thư viện').fill('mat ong')
  await page.getByRole('button', { name: /honey/ }).click()
  await expect(page).toHaveURL(/#bai-hat\/two-cups-of-tea\/3$/)
  await expect(page.locator('.songLine[aria-current]')).toContainText('mật ong')
  await button(page, 'Tiếng Việt').click()
  await expect(page.locator('.songLines')).not.toContainText('mật ong')
  await button(page, 'Nghe giai điệu dòng 3').click()
  await expect(button(page, 'Dừng dòng 3')).toBeVisible()
  await page.getByLabel('Chọn bài hát').selectOption('mary-lamb')
  await expect(button(page, 'Nghe đoạn hát')).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  await page.goBack()
  await expect(page.getByLabel('Tìm trong thư viện')).toHaveValue('mat ong')
})

test('the real audio clock plays sung and instrumental cues and stops at the next lyric', async ({ page }) => {
  // Observe native media without stubbing play(), pause(), decoding or time.
  await page.addInitScript(() => {
    const NativeAudio = window.Audio
    window.Audio = class extends NativeAudio {
      constructor(source) {
        super(source)
        window.lastTrack = this
      }
    }
  })
  const status = () => page.evaluate(() => {
    const track = window.lastTrack
    return track && { time: track.currentTime, paused: track.paused, error: track.error?.code }
  })
  await page.goto('/#bai-hat')
  await button(page, 'Nghe câu hát 1').click()
  await expect.poll(async () => (await status())?.time).toBeGreaterThan(0.1)
  expect((await status()).paused).toBe(false)
  await expect.poll(async () => (await status()).paused, { timeout: 7000 }).toBe(true)
  const first = await status()
  expect(first.error).toBeUndefined()
  expect(Math.abs(first.time - 4.56)).toBeLessThan(0.2)
  await button(page, 'Nghe câu hát 2').click()
  await expect.poll(async () => (await status()).time).toBeGreaterThan(4.65)
  expect((await status()).paused).toBe(false)
  await button(page, 'Tự nhớ').click()
  expect((await status()).paused).toBe(true)
  await page.goto('/#bai-hat/two-cups-of-tea/3')
  await button(page, 'Nghe giai điệu dòng 3').click()
  await expect.poll(async () => (await status()).time).toBeGreaterThan(1)
  const melody = await status()
  expect(melody.paused).toBe(false)
  await expect.poll(async () => (await status()).time).toBeGreaterThan(melody.time + 0.1)
})
