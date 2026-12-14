import { expect, test } from '@playwright/test'
import { existsSync } from 'node:fs'
import { assetDirectory } from '../src/pronunciation-assets.js'

const action = 'Kiểm tra phát âm trên máy'
const matchingAudio = new URL('../public/audio/reading/0-0.mp3', import.meta.url).pathname
const prepared = existsSync(new URL('../public/' + assetDirectory + 'pronunciada-en.bin.0', import.meta.url))

test('pronunciation supports only fixed sentences and does not fetch the model before opting in', async ({ page }) => {
  const requests = []
  page.on('request', r => requests.push(r.url()))
  await page.goto('/#luyen-doc')
  await expect(page.getByText('Chọn một câu có sẵn trong bài đọc để dùng tính năng này.')).toBeVisible()
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await expect(page.getByText('Ghi âm hoặc chọn tệp âm thanh ở trên trước khi kiểm tra.')).toBeVisible()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await expect(page.getByRole('button', { name: action })).toBeEnabled()
  expect(requests.filter(url => /\/pronunciation\/|\.wasm/.test(url))).toEqual([])
  await page.getByLabel('Văn bản riêng').fill('My custom sentence.')
  await page.getByRole('button', { name: 'Dùng đoạn này', exact: true }).click()
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await expect(page.getByRole('button', { name: action })).toHaveCount(0)
})

test('real WASM scoring of built-in sample on a narrow screen stays local', async ({ page }) => {
  test.skip(!prepared, 'Run npm run pronunciation:assets to prepare verified on-device model assets')
  test.setTimeout(120_000)
  await page.setViewportSize({ width: 375, height: 812 })
  const requests = []
  page.on('request', r => requests.push([r.method(), r.url()]))
  await page.goto('/#luyen-doc')
  const origin = new URL(page.url()).origin
  await page.route('**/*', route =>
    route.request().method() === 'GET' && route.request().url().startsWith(origin + '/')
      ? route.continue() : route.abort())
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await page.getByRole('button', { name: action }).click()
  await expect(page.getByRole('button', { name: 'Nghe câu mẫu' })).toBeVisible({ timeout: 100_000 })
  await expect(page.locator('.pronunciationSounds').first()).toContainText('/ɪ/')
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(375)
  expect(requests.some(([method, url]) => method !== 'GET' || !url.startsWith(origin + '/'))).toBe(false)
  expect(requests.filter(([, url]) => url.includes(assetDirectory))).toHaveLength(4)
})

test('wrong-passage audio is withheld by the real model', async ({ page }) => {
  test.skip(!prepared, 'Requires the verified local model files')
  test.setTimeout(120_000)
  await page.goto('/#luyen-doc')
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  const wrongAudio = new URL('../public/audio/reading/3-1.mp3', import.meta.url).pathname
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(wrongAudio)
  await page.getByRole('button', { name: action }).click()
  await expect(page.getByText(/Chưa chấm được/)).toBeVisible({ timeout: 100_000 })
})
