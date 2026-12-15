import { expect, test } from '@playwright/test'

const button = (page, name) => page.getByRole('button', { name, exact: true })

test('without AI: no deployment instructions or inaccessible live controls', async ({ page }) => {
  for (const path of ['/', '/#thu-vien', '/#tien-do', '/#luyen-doc']) {
    await page.goto(path)
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    expect(await page.locator('body').innerText()).not.toMatch(/\.env|TiDB|Nhận diện trực tiếp|Live transcription/i)
  }
  await button(page, 'Giọng AI và tệp khóa').click()
  const dialog = page.getByRole('dialog')
  await expect(dialog).not.toContainText(/\.env|TiDB|Chế độ Live/i)
  await page.getByLabel('Nạp tệp khóa').setInputFiles({
    name: 'fixture.txt', mimeType: 'text/plain', buffer: Buffer.from('GEMINI_API_KEY_1=AQ.fixture'),
  })
  await dialog.getByRole('checkbox', { name: /Tôi đã kiểm tra/ }).check()
  await button(page, 'Dùng cấu hình này').click()
  await expect(button(page, 'Nhận diện trực tiếp · Google')).toBeVisible()
  await expect(page.getByRole('contentinfo')).toContainText('Nhận diện trực tiếp · Google')
  // A full reload intentionally clears manual credentials.
  await button(page.getByRole('navigation'), 'Hôm nay').click()
  await expect(page).toHaveURL('/')
  await expect(page.getByRole('main')).toHaveAttribute('data-user-state', 'new')
  await expect(button(page, 'Nhận diện trực tiếp · Google')).toHaveAttribute('aria-pressed', 'false')
  await expect(page.getByRole('contentinfo')).toContainText('Nhận diện trực tiếp · Google')
  await button(page.getByRole('navigation'), 'Tiến độ').click()
  await expect(page.getByRole('contentinfo')).not.toContainText('Nhận diện trực tiếp · Google')
})

for (const [userAgent, expected, absent] of [
  [null, /Quyền của trang/, /Safari|iOS/],
  ['Mozilla/5.0 (iPhone) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1', /Safari.*iOS/, /Firefox/],
  ['Mozilla/5.0 (iPhone) AppleWebKit/605.1.15 CriOS/135.0 Mobile/15E148 Safari/604.1', /Cài đặt trên thiết bị/, /Safari/],
  ['Mozilla/5.0 (Macintosh) AppleWebKit/605.1.15 Version/19.0 Safari/605.1.15', /Safari.*máy Mac/, /iOS/],
]) {
  test('permission recovery is browser specific: ' + (userAgent || 'Chromium'), async ({ page }) => {
    await page.addInitScript(ua => {
      if (ua) Object.defineProperty(navigator, 'userAgent', { value: ua })
      navigator.mediaDevices.getUserMedia = async () => { throw new DOMException('', 'NotAllowedError') }
    }, userAgent)
    await page.goto('/')
    await button(page, 'Ghi âm').click()
    const warning = page.getByRole('alert')
    await expect(warning).toContainText('Chưa có quyền dùng micrô')
    await expect(warning).toContainText(expected)
    await expect(warning).not.toContainText(absent)
    await page.getByRole('combobox', {name:'Ngôn ngữ giao diện'}).selectOption('en')
    await expect(warning).toContainText('Microphone permission')
    await expect(warning).not.toContainText(/micrô|quyền|thiết bị/i)
  })
}

test('offline turn uses the matching sample only after an answer, with no scoring or upload', async ({ page }) => {
  const requests = []
  page.on('request', req => {
    if (req.method() === 'POST' || req.url().includes('/__speakly/ai')) requests.push(req.url())
  })
  await page.goto('/#hoi-thoai')
  const comparison = page.getByRole('region', { name: 'Tự so sánh' })
  await button(page, 'Nhập câu trả lời').click()
  const answer = page.getByRole('textbox', { name: 'Câu trả lời của bạn' })
  await answer.fill('   ')
  await expect(comparison).toHaveCount(0)
  await answer.fill('I would like a cold latte.')
  await expect(comparison).toHaveText('Câu mẫu: Could I get an iced latte, please?')
  await button(page, 'Lượt tiếp').click()
  await expect(comparison).toHaveCount(0)
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')
  await expect(comparison).toHaveText('Câu mẫu: A medium, please.')
  await expect(page.getByRole('main')).not.toContainText(/điểm phát âm|Nhận xét của AI|Cài đặt AI để nhận xét/i)
  expect(requests).toEqual([])
})

test('a recording in Conversation counts as prior practice without completing a Speaking sentence', async ({ page }) => {
  await page.goto('/#hoi-thoai')
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')
  await expect(button(page, 'Nghe lại')).toBeVisible()
  await button(page.getByRole('navigation'), 'Luyện nói').click()
  await expect(page.getByRole('main')).toHaveAttribute('data-user-state', 'returning')
  await expect(page.locator('[data-resume-bar]')).toBeVisible()
  await expect(button(page, 'Nhận diện trực tiếp · Google')).toHaveCount(0)
  await page.reload()
  await expect(page.getByRole('main')).toHaveAttribute('data-user-state', 'returning')
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('speakly-stats')).done)).toEqual([])
})
