import { test, expect } from '@playwright/test'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
// Match Vite's development modules and the production build's hashed URLs.
const chunk = names => new RegExp('/(?:src|assets)/(' + names + ')(?:\\.jsx|-[\\w-]+\\.js)(?:\\?.*)?$')

test('Speaking does not request secondary screens, and Back reuses the loaded library', async ({ page }) => {
  const requested = []
  const sections = chunk('Cinema|Dictation|Interview|IpaPractice|Library|Reading|Roleplay|Songs|StudioSection|Study|YouTube')
  page.on('request', request => {
    const name = request.url().match(sections)?.[1]
    if (name) requested.push(name)
  })
  await page.goto('/')
  await button(page, 'Câu tiếp').click()
  await expect(page.getByRole('main')).toContainText('Câu 2/8')
  expect(requested).toEqual([])

  const filter = page.getByLabel('Lọc theo nguồn')
  await button(page, 'Kho bài').click()
  await expect(filter).toBeVisible()
  expect(requested).toEqual(['Library'])
  await button(page, 'Bài hát').click()
  await expect(button(page, 'Nghe đoạn hát')).toBeVisible()
  await page.goBack()
  await expect(filter).toBeVisible()
  expect(requested).toEqual(['Library', 'Songs'])
})

test('a pending dialog can be dismissed without losing focus or reopening on late completion', async ({ page }) => {
  const { promise, resolve } = Promise.withResolvers()
  await page.route(chunk('StudioSection'), async route => {
    await promise
    await route.continue()
  })
  await page.goto('/')
  const opener = button(page, 'Tạo bài luyện với AI')
  await opener.press('Enter')
  const dialog = page.getByRole('dialog')
  await expect(dialog.getByRole('status')).toHaveText('Đang tải…')
  await expect(button(dialog, 'Đóng')).toBeFocused()
  await page.keyboard.press('Escape')
  await expect(opener).toBeFocused()
  const response = page.waitForResponse(chunk('StudioSection'))
  resolve()
  await response
  await expect(dialog).toHaveCount(0)
  await opener.click()
  await expect(dialog.getByLabel('Dạng bài')).toBeVisible()
})

test('a failed chunk leaves navigation available and a reload recovers the exact deep link', async ({ page }) => {
  const study = chunk('Study')
  await page.route(study, route => route.abort())
  await page.goto('/#nam-phut')
  const error = page.getByRole('main').getByRole('alert')
  await expect(error).toContainText('Không tải được mục này')
  await expect(button(page.getByRole('navigation'), 'Hôm nay')).toBeEnabled()
  await page.unroute(study)
  await page.getByLabel('Ngôn ngữ giao diện').selectOption('en')
  await button(error, 'Reload page').click()
  await expect(page.locator('.fiveMinute[data-guide-step]')).toBeVisible()
  await expect(page).toHaveURL(/#nam-phut$/)
  await expect(error).toHaveCount(0)
})
