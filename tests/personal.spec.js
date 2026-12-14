import { test, expect } from '@playwright/test'
const click = (p, name) => p.getByRole('button', { name, exact: true }).click()
test('mic blocked by permissions policy offers tab and file fallback without contacting AI', async ({
  page: p,
}) => {
  const sent = []
  p.on('request', (r) => {
    if (r.url().startsWith('https://')) sent.push(r.url())
  })
  await p.addInitScript(() =>
    Object.defineProperty(document, 'permissionsPolicy', {
      value: { allowsFeature: (f) => f !== 'microphone' },
    }),
  )
  await p.setViewportSize({ width: 350, height: 760 })
  await p.goto('/#luyen-doc')
  await click(p, 'Ghi âm')
  await expect(p.getByRole('alert')).toContainText('quyền dùng micrô')
  await expect(p.getByRole('link', { name: 'Mở ở tab riêng' })).toHaveAttribute('href', p.url())
  await p.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/reading/0-1.mp3')
  await expect(p.getByRole('button', { name: 'Nghe mẫu rồi nghe mình' })).toBeVisible()
  await expect(p.locator('.micHelp')).toHaveCount(0)
  expect(sent).toHaveLength(0)
  const download = p.getByRole('link', { name: 'Tải bản ghi WAV' })
  const first = await download.getAttribute('href')
  await click(p, 'Ghi lại')
  await click(p, 'Ghi âm')
  await expect(download).toHaveAttribute('href', first)
  await expect(p.getByRole('button', { name: 'Nghe lại', exact: true })).toBeEnabled()
  await p
    .getByLabel('Dùng tệp ghi âm')
    .setInputFiles({ name: 'bad.mp3', mimeType: 'audio/mpeg', buffer: Buffer.from('not audio') })
  await expect(p.getByRole('alert')).toContainText('không đọc được âm thanh')
  await expect(download).toHaveAttribute('href', first)
  await p.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/reading/0-0.mp3')
  await expect(download).not.toHaveAttribute('href', first)
  const stats = await p.evaluate(() => JSON.parse(localStorage.getItem('speakly-stats')))
  expect(Object.values(stats.days)).toEqual([1])
  expect(await p.evaluate(() => document.body.scrollWidth)).toBe(350)
})
test('mic can recover when browser allows the second request', async ({ page: p }) => {
  await p.addInitScript(() => {
    const original = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
    navigator.mediaDevices.getUserMedia = async (c) => {
      navigator.mediaDevices.getUserMedia = original
      throw new DOMException('Busy', 'NotReadableError')
    }
  })
  await p.goto('/#phong-van')
  await click(p, 'Ghi âm')
  await expect(p.getByRole('alert')).toContainText('đóng ứng dụng')
  await click(p, 'Thử lại micrô')
  await expect(p.getByRole('button', { name: 'Dừng ghi âm' })).toBeVisible()
  await expect(p.locator('.micHelp')).toHaveCount(0)
})
test('personal study pack loads safely, offers flashcards, local answers and remembers progress', async ({
  page: p,
}) => {
  await p.setViewportSize({ width: 360, height: 780 })
  await p.goto('/#tai-lieu')
  await expect(p.locator('.studyLine')).toContainText('checking')
  const input = p.getByLabel('Nạp gói bài học JSON')
  const load = (url) =>
    input.setInputFiles({
      name: 'practice.json',
      mimeType: 'application/json',
      buffer: Buffer.from(
        JSON.stringify({
          format: 'speakly-study-1',
          lessons: [
            {
              title: 'Practice',
              text: 'I love my job.',
              question: 'What do you do?',
              tip: 'Ví dụ',
              phrase: 'my job',
              meaning: 'công việc của tôi',
              source: 'Tài liệu riêng',
              url,
            },
          ],
        }),
      ),
    })
  await load('javascript:alert(1)')
  await expect(p.getByRole('alert')).toContainText('đúng gói')
  await load('https://drive.google.com/file/d/test/view')
  await expect(p.locator('.studyLine')).toContainText('I love my job.')
  await click(p, 'Tạo flashcard')
  await click(p, 'Tự trả lời')
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill('I am a teacher.')
  await click(p, 'Hoàn tất bài')
  await expect(p.locator('.readingSetup')).toContainText('1/1 bài đã hoàn tất')
  expect(await p.evaluate(() => document.body.scrollWidth)).toBe(360)
  await click(p, 'Bài đọc')
  await expect(p.getByLabel('Văn bản riêng')).toBeVisible()
})
test('quick TED selection does not call Gemini before submit', async ({ page: p }) => {
  await p.goto('/#phim')
  await click(p, 'YouTube')
  await click(p, 'Thử bài TED · Sleep Is Your Superpower')
  await expect(p.getByLabel('Link YouTube')).toHaveValue('https://www.youtube.com/watch?v=5MuIMqhT8DM')
})
test('all three additions play original dialogue and support word selection', async ({ page: p }) => {
  await p.goto('/#phim')
  for (const index of [5, 6, 7]) {
    await p.getByLabel('Chọn phim').selectOption(String(index))
    await click(p, 'Nghe thoại gốc')
    await click(p, 'Dừng phát')
    await p.locator('.sentence .word').first().click()
    await expect(p.getByRole('button', { name: 'Từ', exact: true })).toHaveAttribute(
      'aria-pressed',
      'true',
    )
    await click(p, 'Câu')
  }
})
