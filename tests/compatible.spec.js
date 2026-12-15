import { test, expect } from '@playwright/test'
import { colleagues } from './helpers/dialogues.js'

test('mobile custom provider is explicit, direct, private and clear on failure', async ({ page }) => {
  const calls = []
  const relay = []
  let offline = false
  await page.route('**/__speakly/provider', route => {
    relay.push(route.request().postData())
    return route.abort()
  })
  await page.route('https://vendor.example/v1/chat/completions', async route => {
    calls.push(route.request())
    if (offline) return route.abort('failed')
    const prompt = route.request().postDataJSON().messages[0].content
    const content = prompt === 'Reply with Hello.' ? 'Hello' : prompt.includes('Design one original') ?
      JSON.stringify(colleagues) : JSON.stringify({ usage: 'Clear answer.', suggestion: 'I can meet at two.' })
    return route.fulfill({ json: { choices: [{ message: { content } }] } })
  })
  const button = name => page.getByRole('button', { name, exact: true })
  const settings = () => page.getByRole('dialog').filter({ has: button('OpenAI-compatible') })
  await page.setViewportSize({ width: 320, height: 740 })
  await page.goto('/#hoi-thoai')
  await button('Tạo hội thoại với AI').click()
  await button('Cài đặt Gemini để tạo hội thoại').click()
  await button('OpenAI-compatible').click()
  await expect(settings()).toBeVisible()
  const base = page.getByLabel('Base URL', { exact:true })
  await base.fill('https://vendor.example/v1')
  await page.getByLabel('Model', { exact:true }).fill('demo/text')
  const key = page.locator('#key')
  const consent = page.getByRole('checkbox', { name:/Tôi tin cậy/ })
  await key.fill('fixture-secret-one')
  await base.fill('https://other.example/v1')
  await expect(key).toHaveValue('')
  await base.fill('https://vendor.example/v1')
  await key.fill('fixture-secret-two')
  await consent.check()
  expect(calls).toHaveLength(0)
  expect(await settings().evaluate(e => e.getBoundingClientRect().width)).toBeLessThanOrEqual(320)
  await button('Kiểm tra kết nối').click()
  await expect(page.getByRole('status').filter({ hasText:'API riêng đã trả lời thành công.' })).toBeVisible()
  expect(calls).toHaveLength(1)
  expect(calls[0].postDataJSON().messages[0].content).toBe('Reply with Hello.')
  offline = true
  await button('Kiểm tra kết nối').click()
  await expect(settings().getByText(/CORS/).last()).toContainText('Không kết nối được API riêng')
  offline = false
  await button('Lưu cài đặt').click()
  expect(calls).toHaveLength(2)
  await button('Trao đổi với đồng nghiệp').click()
  await page.getByLabel('Trình độ').selectOption('A2')
  await button('Tạo với API riêng').click()
  await expect(page.locator('.dialogueScript li')).toHaveCount(4)
  await button('Luyện ngay (không lưu)').click()
  await button('Nhập câu trả lời').click()
  await page.locator('.answer textarea').fill('I can meet at two.')
  await button('Nhận xét với OpenAI-compatible').click()
  await expect(page.locator('.result')).toContainText('Clear answer.')
  expect(calls).toHaveLength(4)
  for (const r of calls) {
    expect(r.headers().authorization).toBe('Bearer fixture-secret-two')
    expect(r.postData()).not.toMatch(/inlineData|fixture-secret/)
  }
  expect(relay).toEqual([])
  const stored = await page.evaluate(() => JSON.stringify([localStorage, sessionStorage]))
  expect(stored).not.toMatch(/fixture-secret|vendor\.example/)
  await page.reload()
  expect(calls).toHaveLength(4)
})
