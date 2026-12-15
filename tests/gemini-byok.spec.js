import { test, expect } from '@playwright/test'
import { models } from '../src/gemini.js'

const origin = 'http://127.0.0.1:4184'
const fixtureKey = 'AQ.byok-fixture'
const byName = (page, name) => page.getByRole('button', { name, exact: true })
async function simulate(page) {
  await page.addInitScript(({ model }) => {
    const original = window.fetch
    window.byokCalls = []
    window.fetch = (url, options) => {
      const endpoint = String(url)
      if (!endpoint.startsWith('https://generativelanguage.googleapis.com/') &&
          !endpoint.startsWith('https://api.groq.com/') && endpoint !== '/__speakly/provider') return original(url, options)
      const body = options.body ? JSON.parse(options.body) : null
      const relay = endpoint === '/__speakly/provider'
      window.byokCalls.push({
        endpoint, body, key: options.headers['x-goog-api-key'], auth: options.headers.Authorization,
        credentials: options.credentials, redirect: options.redirect, cache: options.cache,
      })
      if ((relay ? body.url : endpoint).startsWith('https://api.groq.com/')) return Promise.resolve(Response.json({
        choices: [{ message: { content: 'Speak for five minutes each day.' } }],
      }))
      if ((relay ? body.url : endpoint).includes('models?')) return Promise.resolve(Response.json({
        models: [{ name: 'models/' + model, supportedGenerationMethods: ['generateContent'] }],
      }))
      return Promise.resolve(Response.json({
        candidates: [{ content: { parts: [{ text: '{"usage":"Good."}' }] } }],
      }))
    }
  }, { model: models[0] })
  await page.route(origin + '/**', async route => {
    const { pathname, search } = new URL(route.request().url())
    if (pathname === '/__speakly/config') return route.fulfill({ json: { gemini: 2, groq: 2, geminiRender: true } })
    if (pathname.startsWith('/__speakly/')) return route.fulfill({ status: 404 })
    return route.fulfill({ response: await page.request.get(pathname + search) })
  })
  await page.setViewportSize({ width: 360, height: 720 })
  await page.goto(origin + '/#hoi-thoai')
  await expect(byName(page, 'Cài đặt AI')).toHaveAttribute('title', 'Đã nạp cấu hình cá nhân')
}

const settings = page => byName(page, 'Cài đặt AI').click()
const source = page => page.getByLabel('Nguồn key Gemini')
const probe = page => byName(page, 'Kiểm tra model').click()
const calls = page => page.evaluate(() => window.byokCalls)

test('managed is default; a saved personal Gemini key uses only the direct browser route and vanishes on reload', async ({ page }) => {
  await simulate(page)
  await settings(page)
  await expect(source(page)).toHaveValue('managed')
  await expect(page.locator('#key')).toHaveCount(0)
  await probe(page)
  expect((await calls(page))[0]).toMatchObject({ endpoint: '/__speakly/provider', body: { slot: 'server-gemini-1' } })
  expect(JSON.stringify(await calls(page))).not.toContain(fixtureKey)
  await source(page).selectOption('personal')
  await expect(page.getByRole('dialog')).toContainText('không qua Render')
  await expect(byName(page, 'Kiểm tra model')).toBeDisabled()
  expect(await calls(page)).toHaveLength(1)
  await page.locator('#key').fill(fixtureKey)
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await page.getByLabel('Nhớ model và giọng đọc', { exact: false }).check()
  await byName(page, 'Lưu cài đặt').click()
  await settings(page)
  await expect(source(page)).toHaveValue('personal')
  await expect(page.locator('#key')).toHaveValue(fixtureKey)
  await probe(page)
  expect((await calls(page))[1]).toMatchObject({
    endpoint: expect.stringMatching(/^https:\/\/generativelanguage\.googleapis\.com\//),
    key: fixtureKey, credentials: 'omit', redirect: 'error', cache: 'no-store',
  })
  expect(await page.evaluate(() => JSON.stringify({ ...localStorage, ...sessionStorage }))).not.toContain(fixtureKey)
  await source(page).selectOption('managed')
  await expect(page.locator('#key')).toHaveCount(0)
  await byName(page, 'Lưu cài đặt').click()
  await settings(page)
  await probe(page)
  expect((await calls(page))[2]).toMatchObject({ endpoint: '/__speakly/provider', body: { slot: 'server-gemini-1' } })
  expect(JSON.stringify((await calls(page))[2])).not.toContain(fixtureKey)
  await source(page).selectOption('personal')
  await expect(page.locator('#key')).toHaveValue('')
  await page.locator('#key').fill(fixtureKey)
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await byName(page, 'Lưu cài đặt').click()
  await byName(page, 'Nhập câu trả lời').click()
  await page.locator('.answer textarea').fill('Can we move the meeting until Monday?')
  await byName(page, 'Nhận xét với Gemini hoặc Groq').click()
  await expect(page.locator('.result')).toContainText('Good.')
  expect((await calls(page))[3]).toMatchObject({
    endpoint: expect.stringMatching(/^https:\/\/generativelanguage\.googleapis\.com\//),
    key: fixtureKey,
  })
  await page.reload()
  await expect(byName(page, 'Cài đặt AI')).toHaveAttribute('title', 'Đã nạp cấu hình cá nhân')
  await settings(page)
  await expect(source(page)).toHaveValue('managed')
  await expect(page.locator('#key')).toHaveCount(0)
})

test('adding a private Gemini key in advanced settings replaces Gemini relay slots, not Groq settings', async ({ page }) => {
  await simulate(page)
  await settings(page)
  await byName(page, 'Giọng đọc và khóa Gemini, Groq').click()
  await page.getByText('Gemini · 2 key', { exact: true }).click()
  await byName(page, 'Thêm key Gemini').click()
  await page.getByLabel('Gemini key 3', { exact: true }).fill(fixtureKey)
  await expect(page.getByRole('dialog')).toContainText('chỉ dùng các key Gemini riêng')
  await page.getByRole('checkbox', { name: /Tôi đã kiểm tra các key/ }).check()
  await byName(page, 'Dùng cấu hình này').click()
  await settings(page)
  await expect(source(page)).toHaveValue('personal')
  await expect(page.getByRole('checkbox', { name: /Dùng Groq dự phòng cho văn bản/ })).toBeVisible()
  await probe(page)
  expect((await calls(page))[0]).toMatchObject({ key: fixtureKey, credentials: 'omit' })
  expect((await calls(page))[0].endpoint).toMatch(/^https:\/\/generativelanguage\.googleapis\.com\//)
})

test('managed default arriving after explicit personal save does not replace it', async ({ page }) => {
  const response = Promise.withResolvers()
  await page.route(origin + '/__speakly/config', async route => {
    await response.promise
    return route.fulfill({ json: { gemini: 2, groq: 2, geminiRender: true } })
  })
  await page.route(origin + '/**', async route => {
    const { pathname, search } = new URL(route.request().url())
    if (pathname === '/__speakly/config') return route.fallback()
    if (pathname.startsWith('/__speakly/')) return route.fulfill({ status: 404 })
    return route.fulfill({ response: await page.request.get(pathname + search) })
  })
  await page.goto(origin + '/')
  const hydration = page.waitForResponse(origin + '/__speakly/config')
  await settings(page)
  await page.locator('#key').fill(fixtureKey)
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await byName(page, 'Lưu cài đặt').click()
  response.resolve()
  await hydration
  await settings(page)
  await expect(source(page)).toHaveValue('personal')
  await expect(page.locator('#key')).toHaveValue(fixtureKey)
})

test('adding private Groq keys removes managed Groq slots and keeps the selected voice key', async ({ page }) => {
  await simulate(page)
  await settings(page)
  await byName(page, 'Giọng đọc và khóa Gemini, Groq').click()
  await page.getByText('Groq · 2 key', { exact: true }).click()
  await page.getByLabel('Key dùng cho Orpheus').selectOption('2')
  await byName(page, 'Thêm key Groq').click()
  const groq = 'gsk_byokFixture'
  await page.getByLabel('Groq key 3', { exact: true }).fill(groq)
  await expect(page.getByLabel('Key dùng cho Orpheus')).toHaveValue('0')
  await page.getByLabel('Key dùng cho Orpheus').selectOption('1')
  await expect(page.getByRole('dialog')).toContainText('Speakly không dùng key Groq máy chủ')
  await page.getByRole('checkbox', { name: /Tôi đã kiểm tra các key/ }).check()
  await byName(page, 'Dùng cấu hình này').click()
  await byName(page, /^Trợ lý(?: ảo)? Speakly$/).click()
  const input = page.locator('.guideForm input')
  await input.fill('Tôi nên học tiếng Anh thế nào?')
  await input.press('Enter')
  await expect(page.locator('.guideLine.assistant').last()).toContainText('Speak for five minutes each day.')
  expect(await calls(page)).toEqual([expect.objectContaining({
    endpoint: 'https://api.groq.com/openai/v1/chat/completions',
    auth: 'Bearer ' + groq,
    credentials: 'omit',
  })])
  await settings(page)
  await byName(page, 'Giọng đọc và khóa Gemini, Groq').click()
  await page.getByText('Groq · 1 key', { exact: true }).click()
  await expect(page.getByLabel('Key dùng cho Orpheus')).toHaveValue('1')
})

test('wrong vendor and OpenAI keys cannot be saved or probed in native fields', async ({ page }) => {
  await simulate(page)
  await settings(page)
  await source(page).selectOption('personal')
  for (const invalid of ['gsk_synthetic', 'sk-proj-' + 'X'.repeat(160), 'sk-svcacct-synthetic', 'sk-admin-synthetic', 'sk-or-v1-synthetic']) {
    await page.locator('#key').fill(invalid)
    await page.getByRole('checkbox', { name: /Free Tier/ }).check()
    await expect(byName(page, 'Kiểm tra model')).toBeDisabled()
    await expect(byName(page, 'Lưu cài đặt')).toBeDisabled()
    await expect(page.getByRole('dialog').getByRole('alert')).toContainText('không đúng định dạng')
    expect(await calls(page)).toHaveLength(0)
  }
  await page.locator('#key').fill('server-gemini-1')
  await expect(source(page)).toHaveValue('personal')
  await byName(page, 'OpenRouter Free').click()
  await page.locator('#key').fill('sk-proj-' + 'X'.repeat(160))
  await expect(byName(page, 'Lưu cài đặt')).toBeDisabled()
  await page.locator('#key').fill('sk-or-v1-synthetic')
  await expect(byName(page, 'Lưu cài đặt')).toBeEnabled()
  await byName(page, 'Gemini').click()
  await source(page).selectOption('managed')
  await byName(page, 'Giọng đọc và khóa Gemini, Groq').click()
  await page.getByText('Groq · 2 key', { exact: true }).click()
  await byName(page, 'Thêm key Groq').click()
  await page.getByLabel('Groq key 3', { exact: true }).fill('sk-proj-' + 'X'.repeat(160))
  await page.getByRole('checkbox', { name: /Tôi đã kiểm tra các key/ }).check()
  await expect(byName(page, 'Dùng cấu hình này')).toBeDisabled()
  expect(await calls(page)).toHaveLength(0)
})
