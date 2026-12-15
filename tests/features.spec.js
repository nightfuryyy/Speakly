import { test, expect } from '@playwright/test'
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { interviewTracks } from '../src/interviewBank'
const readCatalog = (name) => JSON.parse(readFileSync(`src/${name}.json`, 'utf8'))
const classicFilms = readCatalog('films')
const modernFilms = readCatalog('modernFilms')
const filmCount = classicFilms.length + modernFilms.length
const filmDialogues = readCatalog('dialogues')
const button = (p, name) => p.getByRole('button', { name, exact: true })
const click = (p, name) => button(p, name).click()
const host = 'https://generativelanguage.googleapis.com/**'
async function setup(p, inspect = false) {
  await click(p, 'Cài đặt AI')
  await p.locator('#key').fill('AQ.mockKeyOnly')
  await expect(button(p, 'Kiểm tra model')).toBeDisabled()
  await p.getByRole('dialog').getByRole('checkbox', { name: /Free Tier/ }).check()
  if (inspect) {
    await click(p, 'Kiểm tra model')
    await expect(p.getByRole('status')).toContainText('2 model')
    await expect(p.locator('.settings select option')).toHaveText([
      'gemini-3.5-flash-lite',
      'gemini-3.6-flash',
    ])
  }
  await click(p, 'Lưu cài đặt')
}
test('interview prompts, recorded practice, transcript and summary work without any API', async ({
  page: p,
}) => {
  const posts = []
  p.on('request', (r) => {
    if (r.method() === 'POST') posts.push(r.url())
  })
  await p.goto('/#phong-van')
  for (const track of interviewTracks) {
    await p.getByLabel('Chủ đề').selectOption(track.id)
    await expect(p.locator('.interview h3')).toHaveText(track.questions[0].en)
    for (const [i] of track.questions.entries()) {
      const mp3 = readFileSync('public/audio/interview/' + track.id + '-' + i + '.mp3')
      expect(mp3.length).toBeGreaterThan(5000)
    }
  }
  await click(p, 'Nghe câu hỏi')
  await click(p, 'Dừng phát')
  await p.getByText('Dịch & gợi ý', { exact: true }).click()
  await expect(p.getByText(interviewTracks.at(-1).questions[0].tip)).toBeVisible()
  await click(p, 'Ghi âm')
  await expect(p.locator('.recorder')).toContainText('1:30')
  await p.waitForTimeout(1150)
  await click(p, 'Dừng ghi âm')
  await expect(button(p, 'Nghe lại')).toBeVisible()
  await click(p, 'Câu tiếp')
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill('I earned their trust.')
  await click(p, 'Câu tiếp')
  await click(p, 'Bỏ qua')
  await expect(p.locator('.sessionStats')).toContainText('2/3')
  const download = p.waitForEvent('download')
  await click(p, 'Tải ghi chú')
  expect(readFileSync(await (await download).path(), 'utf8')).toContain('I earned their trust.')
  await click(p, 'Buổi mới')
  await expect(p.getByLabel('Chủ đề')).toBeEnabled()
  expect(posts).toEqual([])
})
test('models list stays within free allowlist, custom interview model and follow-up', async ({
  page: p,
}) => {
  const questions = []
  await p.route(host, async (r) => {
    expect(r.request().headers()['x-goog-api-key']).toBe('AQ.mockKeyOnly')
    expect(r.request().url()).not.toContain('AQ.mockKeyOnly')
    if (r.request().method() === 'GET')
      return r.fulfill({
        json: {
          models: [
            'gemini-3.6-flash',
            'gemini-3.5-flash-lite',
            'expensive-paid',
            'gemini-3.8-flash',
          ].map((id) => ({
            name: 'models/' + id,
            supportedGenerationMethods:
              id === 'gemini-3.8-flash' ? ['embedContent'] : ['generateContent'],
          })),
        },
      })
    questions.push([r.request().url(), r.request().postDataJSON().contents[0].parts[0].text])
    const output = {
      content: 'Hãy làm rõ vai trò.',
      usage: 'Dùng thì quá khứ.',
      suggestion: 'I developed the frontend.',
      reply: 'What challenges did you face?',
      translation: 'Bạn gặp khó khăn gì?',
      hint: 'Mô tả khó khăn và giải pháp.',
      pronunciation: 'Must not appear',
    }
    return r.fulfill({
      json: { candidates: [{ content: { parts: [{ text: JSON.stringify(output) }] } }] },
    })
  })
  await p.goto('/#phong-van')
  await setup(p, true)
  await p.getByLabel('Chủ đề').selectOption('software')
  await expect(p.getByLabel('Model cho buổi phỏng vấn')).toBeVisible()
  await p.getByLabel('Model cho buổi phỏng vấn').selectOption('gemini-3.6-flash')
  await p.getByText('Cá nhân hóa với AI', { exact: true }).click()
  await p.getByLabel('Lưu hồ sơ phỏng vấn trên thiết bị này').check()
  await p.getByPlaceholder('VD. Frontend Developer').fill('Frontend Developer')
  await p.getByPlaceholder('Kỹ năng, nhiệm vụ chính…').fill('React and accessibility')
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill('I develop the frontend.')
  await click(p, 'Nhận xét với Gemini')
  await expect(p.locator('.result')).toContainText('Hãy làm rõ vai trò.')
  await expect(p.locator('.result')).not.toContainText('Must not appear')
  await click(p, 'Luyện câu hỏi tiếp nối')
  await expect(p.locator('.interview h3')).toHaveText('What challenges did you face?')
  expect(questions.length).toBe(1)
  expect(questions[0][0]).toContain('/gemini-3.6-flash:generateContent')
  expect(questions[0][1]).toContain('React and accessibility')
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill('The main challenge was performance.')
  await click(p, 'Nhận xét với Gemini')
  await expect(p.locator('.result')).toContainText('Hãy làm rõ vai trò.')
  expect(questions[1][1]).toContain('I develop the frontend.')
  expect(questions[1][1]).toContain('The main challenge was performance.')
  await expect(button(p, 'Luyện câu hỏi tiếp nối')).toHaveCount(0)
  await click(p, 'Câu tiếp')
  await click(p, 'Bỏ qua')
  await click(p, 'Bỏ qua')
  await expect(p.locator('.sessionStats')).toContainText('2/4')
  expect(await p.evaluate(() => JSON.stringify(localStorage))).not.toMatch(
    /AQ.mockKeyOnly|I develop/,
  )
  expect(await p.evaluate(() => localStorage.getItem('speakly-interview-profile'))).toContain('Frontend Developer')
})
test('rate limit blocks repeat requests while preserving the answer', async ({ page: p }) => {
  let calls = 0
  await p.route(host, async (r) => {
    calls++
    return r.fulfill({ status: 429, json: { error: { details: [{ retryDelay: '35s' }] } } })
  })
  await p.goto('/#phong-van')
  await setup(p)
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill('My first job.')
  await click(p, 'Nhận xét với Gemini')
  await expect(p.getByRole('alert')).toContainText('35 giây')
  await click(p, 'Nhận xét với Gemini')
  await expect(p.getByRole('alert')).toContainText('Hãy chờ thêm')
  await expect(p.locator('.answer textarea')).toHaveValue('My first job.')
  expect(calls).toBe(1)
})
test('store, search and reopen a local film, then delete it', async ({ page: p }) => {
  await p.goto('/#thu-vien')
  await expect(p.locator('.openMovie')).toHaveCount(filmCount)
  await click(p, 'Nhập hàng loạt')
  await p.getByLabel('Chọn nhiều tệp').setInputFiles([
    { name: 'Episode1.mp4', mimeType: 'video/mp4', buffer: readFileSync('tests/test-clip.mp4') },
    {
      name: 'Episode1.en.srt',
      mimeType: 'text/plain',
      buffer: Buffer.from(
        '1\n00:00:00,150 --> 00:00:01,200\nFirst line.\n\n2\n00:00:01,300 --> 00:00:02,100\nAnother line.',
      ),
    },
  ])
  await click(p, 'Lưu vào thư viện')
  await expect(p.getByRole('dialog')).toContainText('Đã lưu 1/1')
  await click(p, 'Xong')
  await p.reload()
  await expect(p.locator('.openMovie')).toHaveCount(filmCount + 1)
  await p.getByLabel('Tìm trong thư viện').fill('another line')
  await p.locator('.searchMatch').click()
  await expect(p.locator('.sentence')).toContainText('Another line')
  await click(p, 'Nghe thoại gốc')
  await click(p, 'Thư viện')
  await p.getByLabel('Tìm trong thư viện').fill('')
  await click(p, 'Xóa Episode1')
  await click(p, 'Xóa')
  await expect(p.locator('.removeMovie')).toHaveCount(0)
  await expect(p.locator('.openMovie')).toHaveCount(filmCount)
  await p.reload()
  await expect(p.locator('.openMovie')).toHaveCount(filmCount)
  await click(p, 'Theo phim')
  await expect(p.getByLabel('Chọn phim')).toHaveValue('0')
})
test('modern movie dialogue, exact single-line shadowing and library search', async ({ page: p }) => {
  await p.goto('/#nghe-chep')
  for (const index of modernFilms.keys()) {
    const film = classicFilms.length + index
    const count = filmDialogues.filter((dialogue) => dialogue.film === film).length
    await p.locator('#library').selectOption(String(film))
    await expect(button(p, 'Phát đoạn nghe')).toBeVisible()
    await expect(p.locator('.dictOptions')).toContainText(`${count} đoạn`)
  }
  await p.locator('#library').selectOption('4')
  await p.locator('#dictText').fill('wrong')
  await click(p, 'Chấm điểm')
  await p.locator('.speakLine').first().click()
  await expect(p.getByLabel('Chọn phim')).toHaveValue('4')
  await click(p, 'Nghe thoại gốc')
  await click(p, 'Dừng phát')
  await click(p, 'Thư viện')
  await p.getByLabel('Tìm trong thư viện').fill('gatekeepers')
  await p.locator('.searchMatch').click()
  await expect(p.locator('.sentence')).toContainText('gatekeepers')
  await expect(p.getByLabel('Chọn phim')).toHaveValue('2')
  await click(p, 'Từ')
  await click(p, 'Nghe thoại gốc')
})
test('spaced review saves date and reopens lesson on mobile', async ({ page: p }) => {
  await p.setViewportSize({ width: 375, height: 810 })
  await p.goto('/')
  await click(p, 'Lưu câu')
  await click(p, 'Ôn tập')
  await click(p, 'Xem đáp án')
  await expect(p.locator('.sp-review-answer')).toContainText('iced latte')
  await p.locator('.sp-review-grade').last().click()
  await expect(p.locator('.sp-review-complete')).toContainText('Hoàn thành phiên ôn tập')
  await p.reload()
  await expect(p.locator('.sp-review-complete')).toContainText('Chưa có câu đến hạn')
  await click(p, 'Ôn tất cả')
  await click(p, 'Mở bài gốc')
  await expect(p.locator('h3')).toContainText('iced latte')
})

test('explicit text probe, unlisted models blocked, key cleared on reload', async ({ page: p }) => {
  let posts = 0
  let empty = true
  await p.route(host, async (route) => {
    const request = route.request()
    if (request.method() === 'GET')
      return route.fulfill({
        json: {
          models: [
            {
              name: empty ? 'models/paid-only' : 'models/gemini-3.1-flash-lite',
              supportedGenerationMethods: ['generateContent'],
            },
          ],
        },
      })
    posts++
    expect(request.url()).toContain('gemini-3.1-flash-lite:generateContent')
    expect(request.postDataJSON().contents[0].parts[0].text).toContain('Hello')
    return route.fulfill({ json: { candidates: [{ content: { parts: [{ text: 'Hello' }] } }] } })
  })
  await p.goto('/')
  await click(p, 'Cài đặt AI')
  await p.locator('#key').fill('AQ.mockKeyOnly')
  await p.getByRole('dialog').getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(p, 'Kiểm tra model')
  await expect(button(p, 'Lưu cài đặt')).toBeDisabled()
  await expect(p.getByRole('status')).toContainText('không liệt kê')
  empty = false
  await click(p, 'Kiểm tra model')
  await expect(button(p, 'Thử model đã chọn')).toBeVisible()
  expect(posts).toBe(0)
  await click(p, 'Thử model đã chọn')
  await expect(p.getByRole('status')).toContainText('đã phản hồi')
  expect(posts).toBe(1)
  await click(p, 'Lưu cài đặt')
  await p.reload()
  await click(p, 'Cài đặt AI')
  await expect(p.locator('#key')).toHaveValue('')
})

test('re-import of the same media and captions skips duplicates', async ({ page: p }, testInfo) => {
  await p.goto('/#thu-vien')
  const folder = testInfo.outputPath('episodes')
  mkdirSync(folder, { recursive: true })
  writeFileSync(folder + '/coffee.mp3', readFileSync('public/audio/0-0.mp3'))
  writeFileSync(folder + '/coffee.srt', '00:00:00,150 --> 00:00:01,200\nHello.')
  for (const attempt of [0, 1]) {
    await click(p, 'Nhập hàng loạt')
    await p.getByLabel('Chọn thư mục').setInputFiles(folder)
    await click(p, 'Lưu vào thư viện')
    await expect(p.getByRole('dialog')).toContainText(attempt ? 'Bỏ qua bản trùng' : 'Đã lưu 1/1')
    await click(p, 'Xong')
  }
  await p.reload()
  await expect(p.locator('.openMovie').filter({ hasText: 'coffee' })).toHaveCount(1)
})
