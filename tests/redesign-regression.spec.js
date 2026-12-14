import { test, expect } from '@playwright/test'
const button = (p, name) => p.getByRole('button', { name, exact: true })
const click = (p, name) => button(p, name).click()
const seed = (p, stars) =>
  p.addInitScript((ids) => {
    localStorage.setItem('speakly-stars', JSON.stringify(ids))
  }, stars)
const grade = async (p) => {
  await click(p, 'Xem đáp án')
  await p.locator('.sp-review-grade').last().click()
}

test('offline chat preserves earlier answers and focuses the input on Enter', async ({ page }) => {
  await page.goto('/#hoi-thoai')
  const input = page.locator('.answer textarea')
  for (const line of ['An iced latte.', 'Small, please.']) {
    await button(page, 'Nhập câu trả lời').press('Enter')
    await expect(input).toBeFocused()
    await input.fill(line)
    await click(page, 'Lượt tiếp')
  }
  await click(page, 'Lượt trước')
  await expect(input).toHaveValue('Small, please.')
  await click(page, 'Lượt tiếp')
  await click(page, 'Lịch sử')
  await expect(page.getByRole('dialog')).toContainText('Small, please.')
})

test('missing word MP3 uses device speech and history restores sentence', async ({ page }) => {
  await seed(page, ['6-1'])
  await page.addInitScript(() => {
    speechSynthesis.speak = (u) => {
      window.spokenWord = u.text
    }
  })
  const missing = []
  page.on('request', (r) => {
    if (r.url().includes('/audio/words/')) missing.push(r.url())
  })
  await page.goto('/#on-tap')
  await click(page, 'Mở bài gốc')
  await click(page, 'Nghe từ museum')
  await expect.poll(() => page.evaluate(() => window.spokenWord)).toBe('museum')
  expect(missing).toEqual([])
  await page.goBack()
  await expect(page.locator('.sp-review-due')).toBeVisible()
  await page.goForward()
  await expect(page.locator('.training h3')).toContainText('museum')
})

test('grading is reflected in banner and stale tab cannot erase unrelated grades', async ({
  page,
  context,
}) => {
  await seed(page, ['0-1', '0-2'])
  await page.goto('/#on-tap')
  const other = await context.newPage()
  await other.goto('/#on-tap')
  await expect(other.locator('.sp-review-due')).toContainText('2 câu')
  await grade(page)
  await grade(page)
  await expect(page.locator('.dueToday')).toContainText('Không có bài đến hạn')
  await grade(other)
  await expect
    .poll(() => other.evaluate(() => Object.keys(JSON.parse(localStorage.getItem('speakly-review'))).sort()))
    .toEqual(['0-1', '0-2'])
})

test('credentials never persist when remembering preferences, including legacy configurations', async ({
  page,
}) => {
  await page.goto('/')
  await page.evaluate(() =>
    localStorage.setItem(
      'speakly-settings',
      JSON.stringify({
        remember: true,
        provider: 'gemini',
        key: 'oldDummy',
        groq: ['oldDummy'],
        spares: ['oldDummy'],
      }),
    ),
  )
  await page.reload()
  await click(page, 'Cài đặt AI')
  await expect(page.locator('#key')).toHaveValue('')
  await expect(page.getByLabel(/Nhớ model/)).toBeChecked()
  await page.locator('#key').fill('newDummy')
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(page, 'Lưu cài đặt')
  expect(await page.evaluate(() => localStorage.getItem('speakly-settings'))).not.toContain('Dummy')
})

test('turning off hosted AI survives reload and can be reversed', async ({ page, request, baseURL }) => {
  const origin = 'http://speakly-test.preview.chatgpt.site'
  let loads = 0
  await page.route(origin + '/**', async (route) => {
    const url = new URL(route.request().url())
    if (url.pathname === '/__speakly/config') {
      loads++
      return route.fulfill({ json: { gemini: 1, groq: 0 } })
    }
    await route.fulfill({ response: await request.get(new URL(url.pathname + url.search, baseURL).href) })
  })
  await page.goto(origin)
  await expect(page.locator('.ai i')).toBeVisible()
  await click(page, 'Cài đặt AI')
  await click(page, 'Tắt AI trong phiên')
  await page.reload()
  await click(page, 'Cài đặt AI')
  expect(loads).toBe(1)
  await click(page, 'Bật lại AI từ cấu hình máy chủ')
  await expect(page.locator('.ai i')).toBeVisible()
  expect(loads).toBe(2)
})

test('review cancels delayed speech before it can play for the next sentence', async ({ page }) => {
  await seed(page, ['6-1', '6-2'])
  let finish
  const delay = new Promise((resolve) => {
    finish = resolve
  })
  await page.route('https://generativelanguage.googleapis.com/**', async (r) => {
    await delay
    await r.fulfill({ status: 503, json: {} }).catch(() => {})
  })
  await page.addInitScript(() => {
    window.spokenWords = []
    speechSynthesis.speak = (u) => window.spokenWords.push(u.text)
  })
  await page.goto('/#on-tap')
  await click(page, 'Cài đặt AI')
  await click(page, 'Giọng đọc · Gemini và Groq · Nạp / tải .env')
  await page.getByLabel('Nạp .env').setInputFiles({
    name: '.env',
    mimeType: 'text/plain',
    buffer: Buffer.from('GEMINI_API_KEY_1=AQ.dummy'),
  })
  await page.getByRole('checkbox', { name: /Tôi đã kiểm tra/ }).check()
  await click(page, 'Dùng cấu hình này')
  await click(page, 'Xem đáp án')
  const requested = page.waitForRequest('https://generativelanguage.googleapis.com/**')
  await click(page, 'Nghe mẫu')
  await requested
  await expect(button(page, 'Dừng phát')).toBeVisible()
  const aborted = page.waitForEvent('requestfailed', (r) => r.url().endsWith('/interactions'))
  await page.locator('.sp-review-grade').last().click()
  await expect(page.locator('.sp-review-progress')).toContainText('2 / 2')
  finish()
  await aborted
  expect(await page.evaluate(() => window.spokenWords)).toEqual([])
})
