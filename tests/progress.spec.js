import { test, expect } from '@playwright/test'
import { randomUUID } from 'node:crypto'

const origin = 'https://speakly-progress.preview.chatgpt.site'
const button = (page, name) => page.getByRole('button', { name, exact: true })
const click = (page, name) => button(page, name).click()
const connect = page => click(page, 'Kiểm tra bản lưu trên máy chủ')
async function hosted({ page, request, baseURL }) {
  const db = { current: { scope: 'a'.repeat(64), revision: null, data: null }, writes: [], reads: 0 }
  await page.route(origin + '/**', async route => {
    const req = route.request()
    const url = new URL(req.url())
    if (url.pathname === '/__speakly/config') return route.fulfill({ json: {} })
    if (url.pathname !== '/__speakly/progress')
      return route.fulfill({ response: await request.get(new URL(url.pathname + url.search, baseURL).href) })
    expect(req.headers()['x-speakly']).toBe('progress')
    expect(req.headers()['referer']).toBeUndefined()
    if (req.method() === 'GET') {
      db.reads++
      return route.fulfill({ json: db.current })
    }
    expect(req.method()).toBe('PUT')
    expect(req.headers().origin).toBe(origin)
    const body = req.postDataJSON()
    db.writes.push(body)
    if (db.current.scope !== body.scope || db.current.revision !== body.revision)
      return route.fulfill({ status: 409, json: { error: 'changed' } })
    const revision = randomUUID()
    db.current = { scope: db.current.scope, revision, data: body.data }
    return route.fulfill({ json: { scope: db.current.scope, revision } })
  })
  await page.goto(origin + '/#tien-do')
  await expect(button(page, 'Kiểm tra bản lưu trên máy chủ')).toBeVisible()
  return db
}

test('no cloud requests before opt-in; clear unavailable status and top-level sign-in; mobile EN', async ({ page, request, baseURL }) => {
  await page.setViewportSize({ width: 320, height: 720 })
  const db = await hosted({ page, request, baseURL })
  expect(db.reads).toBe(0)
  db.current = { status: 'disabled' }
  await connect(page)
  await expect(page.getByText(/chưa bật lưu tiến độ/)).toBeVisible()
  db.current = { status: 'sign-in' }
  await connect(page)
  const link = page.getByRole('link', { name: 'Đăng nhập bằng ChatGPT' })
  await expect(link).toHaveAttribute('href', '/signin-with-chatgpt?return_to=/%23tien-do')
  await expect(link).toHaveAttribute('target', '_top')
  await page.getByLabel('Ngôn ngữ giao diện').first().selectOption('en')
  await expect(page.getByRole('link', { name: 'Sign in with ChatGPT' })).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  expect(db.writes).toHaveLength(0)
})

test('explicit auto-save excludes private data; reload revalidates grant and stopping cancels the pending flush', async ({ page, request, baseURL }) => {
  const db = await hosted({ page, request, baseURL })
  await page.evaluate(() => {
    localStorage.setItem('speakly-interview-profile', '{"title":"PRIVATE"}')
    localStorage.setItem('speakly-flashcards', '{"cards":[{"front":"PRIVATE"}]}')
    localStorage.setItem('speakly-settings', '{"key":"PRIVATE"}')
  })
  await connect(page)
  await click(page, 'Bật tự lưu trên tab này')
  await click(page, 'Hôm nay')
  await click(page, 'Lưu câu')
  await expect.poll(() => db.current.data?.['speakly-stars']).toEqual(['0-0'])
  expect(JSON.stringify(db.writes)).not.toContain('PRIVATE')
  expect(Object.keys(db.current.data)).toEqual(['speakly-stars'])
  await page.reload()
  await click(page, 'Tiến độ')
  await expect(button(page, 'Tắt tự lưu')).toBeVisible()
  expect(db.reads).toBe(2)
  await click(page, 'Hôm nay')
  await click(page, 'Câu tiếp')
  await click(page, 'Lưu câu')
  await click(page, 'Tiến độ')
  await click(page, 'Tắt tự lưu')
  await page.waitForTimeout(1200)
  expect(db.writes).toHaveLength(1)
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('speakly-stars')))).toEqual(['0-1', '0-0'])
})

test('a newer remote copy cannot be overwritten; restoring requires explicit confirmation and leaves private groups untouched', async ({ page, request, baseURL }) => {
  const db = await hosted({ page, request, baseURL })
  await connect(page)
  await click(page, 'Bật tự lưu trên tab này')
  db.current = { ...db.current, revision: randomUUID(), data: { 'speakly-stars': ['1-2'] } }
  await click(page, 'Hôm nay')
  await click(page, 'Lưu câu')
  await click(page, 'Tiến độ')
  await expect(page.getByText(/Đã dừng tự lưu/)).toBeVisible()
  const stars = () => page.evaluate(() => JSON.parse(localStorage.getItem('speakly-stars')))
  expect(await stars()).toEqual(['0-0'])
  expect(db.current.data['speakly-stars']).toEqual(['1-2'])
  await page.evaluate(() => {
    localStorage.setItem('speakly-interview-profile', '{"title":"PRIVATE"}')
    localStorage.setItem('speakly-rate', '1.25')
  })
  await connect(page)
  let confirmation
  page.once('dialog', dialog => { confirmation = dialog.message(); return dialog.dismiss() })
  await click(page, 'Khôi phục từ máy chủ Speakly')
  await expect(button(page, 'Khôi phục từ máy chủ Speakly')).toBeVisible()
  expect(confirmation).toMatch(/nhóm tương ứng.*Các nhóm khác được giữ nguyên/)
  expect(await stars()).toEqual(['0-0'])
  await page.locator('.uiLanguagePicker').selectOption('en')
  page.once('dialog', dialog => { confirmation = dialog.message(); return dialog.accept() })
  const reload = page.waitForEvent('framenavigated', frame => frame === page.mainFrame())
  await click(page, 'Restore from the Speakly server')
  await reload
  expect(confirmation).toMatch(/Only matching data groups.*Other groups will stay unchanged/)
  await expect(button(page, 'Check for a saved copy on the server')).toBeVisible()
  expect(await stars()).toEqual(['1-2'])
  expect(await page.evaluate(() => localStorage.getItem('speakly-rate'))).toBe('1.25')
  expect(await page.evaluate(() => localStorage.getItem('speakly-interview-profile'))).toContain('PRIVATE')
})

test('account changes during restore and corrupt local state cannot overwrite either copy', async ({ page, request, baseURL }) => {
  const db = await hosted({ page, request, baseURL })
  db.current = { ...db.current, revision: randomUUID(), data: { 'speakly-stars': ['1-2'] } }
  await connect(page)
  await expect(button(page, 'Khôi phục từ máy chủ Speakly')).toBeVisible()
  db.current.scope = 'b'.repeat(64)
  await click(page, 'Khôi phục từ máy chủ Speakly')
  await expect(page.getByText(/Đã dừng tự lưu/)).toBeVisible()
  await page.evaluate(() => localStorage.setItem('speakly-stars', '{'))
  await connect(page)
  page.once('dialog', dialog => dialog.accept())
  await click(page, 'Dùng bản trên máy và bật tự lưu')
  await expect(page.getByText(/Không đồng bộ được dữ liệu này/)).toBeVisible()
  expect(db.writes).toHaveLength(0)
  expect(await page.evaluate(() => localStorage.getItem('speakly-stars'))).toBe('{')
})
