import { test, expect } from '@playwright/test'

const pack = {
  format: 'speakly-study-1',
  lessons: [
    {
      title: 'Bài riêng',
      category: 'Công nghệ',
      question: 'What did you learn?',
      text: 'I learned how to test the application.',
      tip: 'Nêu một ví dụ.',
      phrase: 'test the application',
      meaning: 'kiểm thử ứng dụng',
    },
  ],
}
const button = (page, name) => page.getByRole('button', { name, exact: true })
const uploadPack = (page) =>
  page.getByLabel('Nạp gói bài học JSON').setInputFiles({
    name: 'study.json',
    mimeType: 'application/json',
    buffer: Buffer.from(JSON.stringify(pack)),
  })

test('hosted five-minute routine falls back to public lessons and can retry the private library', async ({
  page,
  request,
  baseURL,
}) => {
  const origin = 'http://speakly-test.preview.chatgpt.site'
  let attempts = 0
  await page.route(origin + '/**', async (route) => {
    const url = new URL(route.request().url())
    if (url.pathname === '/speakly-capabilities.json') {
      return route.fulfill({ json: { personalStudy: true } })
    }
    if (url.pathname === '/__speakly/study') {
      if (++attempts === 1) return route.fulfill({ status: 404 })
      return route.fulfill({ json: pack })
    }
    const response = await request.get(new URL(url.pathname + url.search, baseURL).href)
    await route.fulfill({ response })
  })
  await page.goto(origin + '/#nam-phut')
  await expect(page.getByRole('status')).toContainText('Chưa tải được kho cá nhân')
  await expect(page.locator('.studyLine')).toContainText('I start my day')
  await expect(button(page, 'Nghe mẫu')).toBeEnabled()
  await button(page, 'Tải lại kho bài').click()
  await expect(page.locator('.studyLine')).toContainText(pack.lessons[0].text)
  expect(attempts).toBe(2)
})

for (const advertised of ['public', 'missing', 'non-boolean']) {
  test('built-in lessons do not call the private endpoint: ' + advertised, async ({ page, request, baseURL }) => {
    const origin = 'http://speakly-public.preview.chatgpt.site'
    let checks = 0
    const privateRequests = []
    page.on('request', (r) => {
      if (new URL(r.url()).pathname === '/__speakly/study') privateRequests.push(r.url())
    })
    await page.route(origin + '/**', async (route) => {
      const url = new URL(route.request().url())
      if (url.pathname === '/speakly-capabilities.json') {
        checks++
        if (advertised === 'missing') return route.fulfill({ status: 404 })
        if (advertised === 'non-boolean') return route.fulfill({ json: { personalStudy: 'true' } })
      }
      if (url.pathname === '/__speakly/study') return route.fulfill({ status: 404 })
      await route.fulfill({ response: await request.get(new URL(url.pathname + url.search, baseURL).href) })
    })
    for (const [hash, selector] of [['#nam-phut', '.studyLine'], ['#kho-bai-noi', '[aria-label="Kho bài nói"]']]) {
      const capability = page.waitForResponse((r) => new URL(r.url()).pathname === '/speakly-capabilities.json')
      await page.goto(origin + '/?view=' + hash.slice(1) + hash)
      await capability
      await expect(page.locator(selector).first()).toBeVisible()
      await expect(page.getByText('Chưa tải được kho cá nhân', { exact: false })).toHaveCount(0)
      await expect(button(page, 'Tải lại kho bài')).toHaveCount(0)
    }
    expect(checks).toBe(2)
    expect(privateRequests).toEqual([])
  })
}

test('reimporting a legacy pack restores completed lessons, current step and review dates', async ({
  page,
}) => {
  const legacy = 'item0-' + pack.lessons[0].title
  const oldPrompt = legacy + '#0'
  const future = '2099-01-01'
  await page.addInitScript(
    ({ legacy, oldPrompt, future }) => {
      if (localStorage.getItem('study-recovery-fixture')) return
      localStorage.setItem('study-recovery-fixture', '1')
      localStorage.setItem('speakly-drills', JSON.stringify([legacy, 'work0']))
      localStorage.setItem(
        'speakly-five-minute',
        JSON.stringify({
          active: { id: oldPrompt, step: 3 },
          reviews: { [oldPrompt]: future, 'item0-Removed pack#0': '2020-01-01' },
          intervals: { [oldPrompt]: 3 },
        }),
      )
    },
    { legacy, oldPrompt, future },
  )
  await page.goto('/#luyen-noi')
  await expect(page.getByRole('main')).not.toContainText('Lộ trình 5 phút')
  await page.goto('/#tai-lieu')
  await uploadPack(page)
  await expect(page.locator('.readingSetup')).toContainText('1/1 bài đã hoàn tất')
  const done = await page.evaluate(() => JSON.parse(localStorage.getItem('speakly-drills')))
  expect(done).toEqual([expect.stringMatching(/^item-[a-z0-9]+-0$/), 'work0'])
  await page.goto('/#nam-phut')
  await uploadPack(page)
  await expect(button(page, 'Hẹn ôn sau 7 ngày')).toBeVisible()
  await expect
    .poll(() => page.evaluate(() => JSON.parse(localStorage.getItem('speakly-five-minute'))))
    .toMatchObject({
      active: { id: done[0] + '#0', step: 3 },
      reviews: { [done[0] + '#0']: future, 'item0-Removed pack#0': '2020-01-01' },
      intervals: { [done[0] + '#0']: 3 },
    })
  await button(page, 'Hẹn ôn sau 7 ngày').click()
  await expect(page.getByRole('heading', { name: 'Đã hoàn thành buổi luyện' })).toBeVisible()
})

test('saved category and level outside the current library leave public results reachable', async ({
  page,
}) => {
  await page.addInitScript(() =>
    localStorage.setItem(
      'speakly-library-filters',
      JSON.stringify({
        category: 'Công nghệ',
        level: 'C1',
        query: 'meet a deadline',
      }),
    ),
  )
  await page.goto('/#kho-bai-noi')
  await expect(page.getByLabel('Chủ đề bài nói')).toHaveValue('')
  await expect(page.getByLabel('Trình độ bài nói')).toHaveValue('')
  await expect(page.getByLabel('Tìm bài nói')).toHaveValue('meet a deadline')
  await expect(page.getByText('1 bài phù hợp')).toBeVisible()
  await expect(button(page, 'Chọn câu ngẫu nhiên')).toBeEnabled()
})

for (const available of [true, false]) {
  test('private study is independent of TiDB, service available: ' + available, async ({ page }) => {
    await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
    const calls = []
    await page.route('**/__speakly/content?*', route => {
      const kind = new URL(route.request().url()).searchParams.get('kind')
      return route.fulfill(available ? { json: { kind, items: [], next: null } }
        : { status: 503, json: { error: 'not_configured' } })
    })
    await page.route('**/speakly-capabilities.json', route => {
      calls.push(route.request().method())
      return route.fulfill({ json: { personalStudy: true } })
    })
    await page.route('**/__speakly/study', route => {
      calls.push(route.request().method())
      return route.fulfill({ json: pack })
    })
    await page.goto('/#nam-phut')
    await expect(page.locator('.studyLine')).toContainText(pack.lessons[0].text)
    expect(calls).toEqual(['GET', 'POST'])
  })
}
