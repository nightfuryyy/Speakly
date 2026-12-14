import { test, expect } from '@playwright/test'
import { readBackup, restoreBackup, exportBackup } from '../src/backup.js'
import { transcriptionReason } from '../src/transcription.js'

test('rejects malformed data before writing, rolls back on quota and reports skipped keys', () => {
  const store = new Map([
    ['speakly-rate', '1'],
    ['speakly-stars', '["0-0"]'],
    ['speakly-stats', '{'],
  ])
  const before = new Map(store)
  const previous = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    value: {
      getItem: (key) => store.get(key) ?? null,
      setItem(key, value) {
        if (key === 'speakly-stars') throw new Error('QuotaExceededError')
        store.set(key, value)
      },
      removeItem: (key) => store.delete(key),
    },
  })
  try {
    const read = (data) => readBackup(JSON.stringify({ format: 'speakly-backup-1', data }))
    expect(() => read({ 'speakly-stats': { days: {} } })).toThrow()
    expect(() => read({ 'speakly-stars': ['99-99'] })).toThrow()
    const changes = read({ 'speakly-rate': 1.25, 'speakly-drills': ['work0'], 'speakly-stars': [] })
    expect(() => restoreBackup(changes)).toThrow(/giữ lại/)
    expect(store).toEqual(before)
    expect(exportBackup().skipped).toEqual(['speakly-stats'])
  } finally {
    if (previous) Object.defineProperty(globalThis, 'localStorage', previous)
    else delete globalThis.localStorage
  }
})

test('recognized provider errors survive a relay without returning upstream text', () => {
  const reason = transcriptionReason({ error: { message: 'User location is not supported' } })
  expect(reason).toBe('region')
  expect(transcriptionReason({ error: { message: 'Provider request failed', reason } })).toBe('region')
  expect(transcriptionReason({ error: { status: 'PERMISSION_DENIED' } })).toBe('permission')
})

test('malformed saved data does not block startup, profile storage requires consent', async ({ page }) => {
  await page.addInitScript(() => localStorage.setItem('speakly-stats', '{"days":{}}'))
  await page.goto('/#phong-van')
  const job = page.getByLabel('Công việc hiện tại')
  await job.fill('QA example')
  await page.reload()
  await expect(job).toHaveValue('')
  await job.fill('Sample role')
  await page.getByLabel('Lưu hồ sơ phỏng vấn trên thiết bị này').check()
  await page.reload()
  await expect(job).toHaveValue('Sample role')
  await page.getByRole('button', { name: 'Xóa hồ sơ phỏng vấn' }).click()
  await expect(job).toHaveValue('')
  expect(await page.evaluate(() => localStorage.getItem('speakly-interview-profile'))).toBeNull()
})

test('three-question interview does not read a fourth question on completion', async ({ page }) => {
  await page.addInitScript(() => {
    window.samples = []
    HTMLMediaElement.prototype.play = async function () {
      window.samples.push(this.src)
    }
  })
  await page.goto('/#phong-van')
  for (let i = 0; i < 3; i++) await page.getByRole('button', { name: 'Bỏ qua' }).click()
  await expect(page.locator('.interviewEnd')).toBeVisible()
  expect(await page.evaluate(() => window.samples.map((s) => new URL(s).pathname))).toEqual([
    '/audio/interview/general-1.mp3',
    '/audio/interview/general-2.mp3',
  ])
})

test('opening a legacy interview profile keeps it intact until explicitly cleared', async ({ page }) => {
  await page.goto('/')
  await page.evaluate(() =>
    localStorage.setItem('speakly-interview-profile', JSON.stringify({ title: 'Old role' })),
  )
  await page.goto('/#phong-van')
  await expect(page.getByPlaceholder('VD. Frontend Developer')).toHaveValue('Old role')
  await page.reload()
  await expect(page.getByPlaceholder('VD. Frontend Developer')).toHaveValue('Old role')
  await page.getByRole('button', { name: 'Xóa hồ sơ phỏng vấn' }).click()
  expect(await page.evaluate(() => localStorage.getItem('speakly-interview-profile'))).toBeNull()
})

test('backup UI identifies skipped groups, excludes profile and restores stars after reload', async ({
  page,
}) => {
  await page.goto('/#tien-do')
  await page.evaluate(() => {
    localStorage.setItem('speakly-stars', '["0-0"]')
    localStorage.setItem('speakly-stats', '{')
    localStorage.setItem('speakly-interview-profile', '{"title":"private"}')
  })
  const download = page.waitForEvent('download')
  await page.getByRole('button', { name: 'Xuất toàn bộ' }).click()
  const file = await (await download).path()
  await expect(page.locator('.dataBackup [role=alert]')).toContainText('Tiến độ')
  const { readFile } = await import('node:fs/promises')
  const buffer = await readFile(file)
  const { data } = JSON.parse(buffer)
  expect(data['speakly-stars']).toEqual(['0-0'])
  expect(data['speakly-interview-profile']).toBeUndefined()
  await page.evaluate(() => localStorage.removeItem('speakly-stars'))
  page.once('dialog', (dialog) => dialog.accept())
  const reload = page.waitForEvent('framenavigated', (frame) => frame === page.mainFrame())
  await page
    .locator('.dataBackup input[type=file]')
    .setInputFiles({ name: 'backup.json', mimeType: 'application/json', buffer })
  await reload
  await expect(page.locator('.dataBackup')).toBeVisible()
  expect(await page.evaluate(() => localStorage.getItem('speakly-stars'))).toBe('["0-0"]')
})
