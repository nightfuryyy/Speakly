import { test, expect } from '@playwright/test'

const vi = [
  ['micro-dictation', 'Nghe chép chỗ dễ sót'],
  ['gist-detail', 'Nghe ý chính và chi tiết'],
  ['sound-transfer', 'Nghe phân biệt âm'],
  ['echo-shadow', 'Nhắc theo cụm và Shadowing'],
  ['retell-432', 'Kể lại 4–3–2'],
  ['information-gap', 'Hội thoại tìm thông tin thiếu'],
]

test('the six advanced drills live in their own navigation group and never become the default', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 690 })
  await page.goto('/')
  const nav = page.getByRole('navigation', { name: 'Điều hướng' })
  const main = page.getByRole('main')
  await expect(main.locator('[data-advanced-drill]')).toHaveCount(0)
  const entry = nav.getByRole('button', { name: 'Nâng cao', exact: true })
  await expect(entry).toBeInViewport()
  expect(await nav.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true)
  await entry.click()
  await expect(page).toHaveURL(/#nang-cao$/)
  await expect(entry).toHaveAttribute('aria-current', 'true')
  await expect(main.getByRole('heading', { level: 1, name: 'Bài luyện nâng cao' })).toBeVisible()
  await expect(main.locator('[data-advanced-drill]')).toHaveCount(6)
  for (const [kind, title] of vi) {
    const button = main.locator('[data-advanced-drill="' + kind + '"]')
    await expect(button).toHaveAccessibleName(title)
    await button.click()
    await expect(main.getByRole('heading', { name: title, exact: true }).first()).toBeFocused()
    await expect(main.getByText('Đang mở bài luyện…', { exact: true })).toHaveCount(0)
    await expect(main.getByText('Không mở được bài luyện này.', { exact: false })).toHaveCount(0)
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1)).toBe(true)
    await main.getByRole('button', { name: 'Về danh sách Nâng cao' }).click()
    await expect(button).toBeFocused()
  }
  await nav.getByRole('button', { name: 'Hôm nay', exact: true }).click()
  await expect(main.locator('[data-advanced-drill]')).toHaveCount(0)
  await expect(main.locator('.speakingActions').getByRole('button').first()).toHaveAccessibleName('Chọn chủ đề')
  await expect(main.getByRole('button', { name: 'Luyện phát âm IPA' })).toBeVisible()
})

test('advanced supports a direct URL and the English UI without forcing AI setup', async ({ page }) => {
  await page.goto('/#nang-cao')
  await expect(page.getByRole('heading', { level: 1, name: 'Bài luyện nâng cao' })).toBeVisible()
  await page.getByLabel('Ngôn ngữ giao diện').selectOption('en')
  const nav = page.getByRole('navigation', { name: 'Navigation' })
  await expect(nav.getByRole('button', { name: 'Advanced', exact: true })).toHaveAttribute('aria-current', 'true')
  await expect(page.getByRole('heading', { level: 1, name: 'Advanced practice' })).toBeVisible()
  await expect(page.locator('[data-advanced-drill]')).toHaveCount(6)
  await page.getByRole('button', { name: 'Micro-dictation', exact: true }).click()
  await expect(page.getByRole('heading', { name: 'Micro-dictation', exact: true }).first()).toBeVisible()
  await expect(page.getByRole('dialog')).toHaveCount(0)
})

test('advanced stays local when server lessons are selected', async ({ page }) => {
  const requests = []
  const errors = []
  page.on('pageerror', error => errors.push(error.message))
  await page.route('**/__speakly/content?*', route => {
    const kind = new URL(route.request().url()).searchParams.get('kind')
    requests.push(kind)
    return route.fulfill({ json: { kind, items: [], next: null } })
  })

  await page.goto('/#thu-vien')
  await page.getByRole('button', { name: 'Bài học từ máy chủ Speakly', exact: true }).click()
  await expect(page.locator('.contentPicker [role="status"]')).toContainText('Đang dùng bài có sẵn.')
  expect([...requests].sort()).toEqual(['film', 'song', 'topic'])

  const nav = page.getByRole('navigation', { name: 'Điều hướng' })
  const main = page.getByRole('main')
  await nav.getByRole('button', { name: 'Nâng cao', exact: true }).click()
  await expect(page).toHaveURL(/#nang-cao$/)
  await expect(main.getByRole('heading', { level: 1, name: 'Bài luyện nâng cao' })).toBeVisible()
  await expect(main.getByRole('region', { name: 'Nguồn bài học' })).toHaveCount(0)

  await page.reload()
  await expect(main.locator('[data-advanced-drill]')).toHaveCount(6)
  await main.locator('[data-advanced-drill="micro-dictation"]').click()
  await expect(main.getByRole('button', { name: 'Nghe đoạn này', exact: true })).toBeVisible()
  expect([...requests].sort()).toEqual(['film', 'song', 'topic'])

  await nav.getByRole('button', { name: 'Hôm nay', exact: true }).click()
  await expect.poll(() => requests.filter(kind => kind === 'topic').length).toBe(2)
  expect(errors).toEqual([])
})
