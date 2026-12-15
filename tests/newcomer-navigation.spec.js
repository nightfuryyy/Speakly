import { test, expect } from '@playwright/test'
import { wav } from '../src/audio.js'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const nav = page => page.getByRole('navigation')
const main = page => page.getByRole('main')

async function scrollDown(page) {
  const top = await page.evaluate(() => {
    window.scrollTo({ top: 600, behavior: 'instant' })
    return window.scrollY
  })
  expect(top).toBeGreaterThan(0)
}

test('5 minutes stays in Today, completes four real steps and returns to the same sentence', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto('/')
  await button(page, 'Câu tiếp').click()
  await scrollDown(page)
  await main(page).getByRole('button', { name: /^Luyện 5 phút/ }).click()
  await expect(page).toHaveURL(/\/#nam-phut$/)
  expect(await page.evaluate(() => scrollY)).toBe(0)
  await expect(button(nav(page), 'Hôm nay')).toHaveAttribute('aria-current', 'true')
  await expect(button(nav(page), 'Luyện nói')).toHaveAttribute('aria-current', 'page')
  await expect(main(page).getByRole('heading', { name: 'Buổi 5 phút' })).toBeVisible()
  await expect(main(page)).toContainText('Bước 1/4')
  await expect(button(main(page), 'Bài đọc')).toHaveCount(0)
  await button(page, 'Nghe mẫu').click()
  await button(page, 'Tiếp tục ghi âm').click()
  await expect(main(page)).toContainText('Bước 2/4')
  const tone = Float32Array.from({ length: 16_000 }, (_, i) => 0.2 * Math.sin(i / 12))
  await page.getByLabel('Dùng tệp ghi âm', { exact: true }).setInputFiles({
    name: 'practice.wav', mimeType: 'audio/wav', buffer: Buffer.from(await wav([tone], 16_000).arrayBuffer()),
  })
  await button(page, 'Đã sửa một điểm').click()
  await expect(main(page)).toContainText('Bước 3/4')
  await button(page, 'Nhập câu trả lời').click()
  await page.getByLabel('Câu trả lời của bạn', { exact: true }).fill('I meet my team at nine.')
  await button(page, 'Hoàn thành câu mới').click()
  await expect(main(page)).toContainText('Bước 4/4')
  await button(page, 'Hẹn ôn ngày mai').click()
  await expect(button(page, 'Về Luyện nói')).toHaveAttribute('data-primary', 'true')
  await expect(main(page).getByRole('button', { name: /câu đến hạn/ })).toHaveCount(0)
  await expect(button(page, 'Luyện bài khác')).toBeVisible()
  await button(page, 'Về Luyện nói').click()
  await expect(page).toHaveURL('/')
  await expect(main(page)).toContainText('Câu 2/8')
})

test('direct link restores a routine and its due sentences lead back to Speaking', async ({ page }) => {
  await page.addInitScript(() => {
    localStorage.setItem('speakly-five-minute', JSON.stringify({ active: { id: 'work0#1', step: 3 } }))
    localStorage.setItem('speakly-stars', JSON.stringify(['0-0', '0-1']))
  })
  await page.goto('/#nam-phut')
  await expect(main(page)).toContainText('Bước 4/4')
  await button(main(page), 'Luyện nói').click()
  await expect(page).toHaveURL('/')
  await page.goBack()
  await expect(main(page)).toContainText('Bước 4/4')
  await button(page, 'Hẹn ôn ngày mai').click()
  await button(page, 'Ôn 2 câu đến hạn').click()
  await expect(page.getByRole('region', { name: 'Phiên ôn tập' })).toBeVisible()
  await button(page, 'Về Luyện nói').click()
  await expect(page).toHaveURL('/')
})

test('four navigation changes, direct hash, Back and Forward all reset scroll immediately', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 680 })
  await page.goto('/')
  for (const name of ['Kho bài', 'Ôn tập', 'Tiến độ', 'Hôm nay']) {
    await scrollDown(page)
    await button(nav(page), name).click()
    await expect.poll(() => page.evaluate(() => scrollY), { timeout: 100, intervals: [10] }).toBe(0)
    await expect(button(nav(page), name)).toHaveAttribute('aria-current', 'true')
  }
  await scrollDown(page)
  await page.evaluate(() => { location.hash = '#nam-phut' })
  await expect.poll(() => page.evaluate(() => scrollY), { timeout: 100, intervals: [10] }).toBe(0)
  await expect(button(nav(page), 'Hôm nay')).toHaveAttribute('aria-current', 'true')
  await expect(main(page)).toContainText('Bước 1/4')
  await scrollDown(page)
  await page.goBack()
  await expect(page).toHaveURL('/')
  expect(await page.evaluate(() => scrollY)).toBe(0)
  await scrollDown(page)
  await page.goForward()
  await expect(page).toHaveURL(/#nam-phut$/)
  expect(await page.evaluate(() => scrollY)).toBe(0)
})

for (const width of [390, 1440]) {
  test('interview checkboxes stay 20px and inline at ' + width, async ({ page }) => {
    await page.setViewportSize({ width, height: 844 })
    await page.goto('/#phong-van')
    const boxes = main(page).getByRole('checkbox')
    await expect(boxes).toHaveCount(2)
    for (const input of await boxes.all()) {
      const [box, label] = await input.evaluate(el => [
        el.getBoundingClientRect(), el.labels[0].getBoundingClientRect(),
      ])
      expect(box.width).toBe(20)
      expect(box.height).toBe(20)
      expect(Math.abs(box.top - label.top)).toBeLessThan(8)
      expect(Math.abs(box.left - label.left)).toBeLessThan(8)
    }
  })

  test('Escape restores all four opening buttons at ' + width, async ({ page }) => {
    await page.setViewportSize({ width, height: 844 })
    await page.goto('/')
    for (const name of ['Cài đặt AI', width < 900 ? 'Chọn chủ đề' : 'Tất cả', 'YouTube', 'Câu đã lưu']) {
      const opener = button(page, name)
      // Model browsers where a pointer click doesn't move keyboard focus.
      await opener.evaluate(el => el.addEventListener('mousedown', e => e.preventDefault(), { once: true }))
      await opener.click()
      await expect(page.getByRole('dialog')).toBeVisible()
      await page.keyboard.press('Escape')
      await expect(page.getByRole('dialog')).toHaveCount(0)
      await expect(opener).toBeFocused()
    }
  })
}

test('desktop navigation only offers the active group and the flashcard deck is on the right', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 })
  await page.goto('/')
  for (const [name, labels] of [
    ['Hôm nay', ['Luyện nói', 'Hội thoại', 'Phỏng vấn']],
    ['Kho bài', ['Thư viện', 'Luyện đọc', 'Theo phim', 'Bài hát', 'Nghe chép']],
    ['Tiến độ', []],
    ['Ôn tập', ['Ôn câu đã lưu', 'Flashcard']],
  ]) {
    const tab = button(nav(page), name)
    await tab.click()
    await expect(tab).toHaveAttribute('aria-current', 'true')
    await expect(nav(page).getByRole('button')).toHaveCount(4 + labels.length)
    if (labels.length) {
      const choices = nav(page).getByRole('group', { name })
      await expect(choices.getByRole('button')).toHaveText(labels)
      const first = await tab.boundingBox()
      expect((await choices.boundingBox()).y).toBeGreaterThanOrEqual(first.y + first.height)
    }
  }
  await button(nav(page), 'Flashcard').click()
  const study = await main(page).getByRole('region', { name: 'Flashcard' }).boundingBox()
  const decks = await main(page).getByRole('complementary', { name: 'Bộ flashcard' }).boundingBox()
  expect(decks.x).toBeGreaterThan(study.x + study.width)
  expect(study.width / (study.width + decks.width)).toBeCloseTo(0.68, 2)
  await button(page, 'Thêm thẻ').click()
  for (const label of ['Mặt trước · Tiếng Anh', 'Mặt sau · Tiếng Việt', 'Ví dụ bằng tiếng Anh', 'Nguồn']) {
    await expect(page.getByRole('dialog').getByRole('textbox', { name: label })).toHaveAttribute('aria-label', label)
  }
})

test('returning from another group preserves the last speaking sentence', async ({ page }) => {
  await page.goto('/')
  await button(page, 'Câu tiếp').click()
  await button(page, 'Câu tiếp').click()
  await button(nav(page), 'Ôn tập').click()
  await button(page, 'Về Luyện nói').click()
  await expect(main(page)).toContainText('Câu 3/8')
  await button(nav(page), 'Kho bài').click()
  await button(nav(page), 'Hôm nay').click()
  await expect(main(page)).toContainText('Câu 3/8')
})

test('the Speakly logo returns to Today without discarding the current sentence', async ({ page }) => {
  await page.goto('/')
  await button(page, 'Câu tiếp').click()
  await button(page, 'Speakly').click()
  await expect(main(page)).toContainText('Câu 2/8')
  await button(nav(page), 'Kho bài').click()
  await button(page, 'Speakly').click()
  await expect(page).toHaveURL('/')
  await expect(main(page)).toContainText('Câu 2/8')
})
