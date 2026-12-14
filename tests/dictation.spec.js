import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { scoreText, shuffle, localClips } from '../src/dictation'
import { transcript, videoLink } from '../src/youtube'
import { clock } from '../src/subtitles'
const films = ['films', 'modernFilms'].flatMap((name) =>
  JSON.parse(readFileSync('src/' + name + '.json')),
)
const dialogues = JSON.parse(readFileSync('src/dialogues.json'))
const button = (p, name) => p.getByRole('button', { name, exact: true })
const click = (p, name) => button(p, name).click()
const videoId = 'abcdefghijk'
const sample = 'https://youtu.be/' + videoId + '?t=1m2s'
const timed = '1:02\nWhat can I do for you?\n1:04 Would you mind if I sat down?'

test('alignment counts missing, extra, substituted words and ignores punctuation', () => {
  expect(scoreText(['You’re right.', 'I am traveling.'], "YOU'RE RIGHT, i AM TRAVELLING!").score).toBe(
    100,
  )
  const missing = scoreText(['one two three four five'], 'one two four five')
  expect(missing.score).toBe(80)
  expect(missing.edits[2]).toEqual({ type: 'missing', expected: 'three', actual: null })
  expect(scoreText(['go go now'], 'go go go now').totals.extra).toBe(1)
  expect(scoreText(['I can swim now'], 'I can sing now').totals).toEqual({
    correct: 3,
    extra: 0,
    wrong: 1,
    missing: 0,
  })
  expect(scoreText(['hi'], 'something else').score).toBe(0)
  const deck = shuffle(15, 2)
  expect(new Set(deck).size).toBe(15)
  expect(deck[0]).not.toBe(2)
})
test('video ID extraction and pasted YouTube captions', () => {
  for (const u of [
    sample,
    'youtube.com/shorts/' + videoId,
    'https://www.youtube.com/watch?v=' + videoId + '&list=999',
    'https://www.youtube-nocookie.com/embed/' + videoId,
  ]) {
    expect(videoLink(u).id).toBe(videoId)
  }
  expect(videoLink(sample).start).toBe(62)
  for (const url of [
    'example.org/watch?v=' + videoId,
    'https://youtube.com.example.org/watch?v=' + videoId,
    'youtu.be/short',
    'javascript:alert(1)',
  ])
    expect(videoLink(url)).toBeNull()
  const cues = transcript(timed)
  expect(cues[0].start).toBe(62)
  expect(cues[1].start).toBe(64)
  expect(localClips({ cues }, 0, true)).toHaveLength(1)
  expect(() => transcript('This has no timestamps')).toThrow()
})
test('all dialogues and single clips load without leaking text, shuffle and score correctly', async ({
  page: p,
}) => {
  await p.goto('/#nghe-chep')
  const seen = new Set()
  for (let i = 0; i < dialogues.length; i++) {
    await expect(button(p, 'Phát đoạn nghe')).toBeVisible()
    const label = await p.locator('.filmLabel').innerText()
    const source = await p.locator('.dictMain .filmSelect span').innerText()
    const clip = dialogues.find((d) => films[d.film].title === source && label.includes(clock(d.start)))
    expect(clip).toBeTruthy()
    expect(seen.has(clip.url)).toBe(false)
    seen.add(clip.url)
    await expect(p.locator('.dictMain')).not.toContainText(clip.lines[0])
    if (!i) {
      await expect(button(p, 'Chấm điểm')).toBeDisabled()
      await click(p, 'Phát đoạn nghe')
      await expect(button(p, 'Tạm dừng')).toBeVisible()
      await click(p, 'Tạm dừng')
      await p.getByLabel('Tốc độ nghe').selectOption('0.75')
      await click(p, 'Lặp lại')
      await click(p, 'Phát từ đầu')
      await expect(button(p, 'Tạm dừng')).toBeVisible()
      await p.locator('#dictText').fill(clip.lines.join(' ').toLowerCase())
      await click(p, 'Chấm điểm')
      await expect(p.locator('.scoreRing')).toHaveText('100%')
      await expect(p.locator('.script')).toContainText(clip.lines[0])
      await click(p, 'Sửa bài')
      await p.locator('#dictText').fill('guess')
      await p.locator('#dictText').press('Control+Enter')
      await expect(p.locator('.edits .missing').first()).toBeVisible()
      await click(p, 'Đoạn tiếp')
    } else await click(p, 'Đổi đoạn')
  }
  await click(p, 'Một câu')
  await expect(button(p, 'Phát đoạn nghe')).toBeVisible()
  await p.reload()
  await expect(p.locator('.dictHistory')).toContainText('2 lượt')
  for (const width of [320, 375, 390, 530, 600, 780, 900, 910, 990, 1024, 1100, 1440]) {
    await p.setViewportSize({ width, height: 850 })
    expect(await p.evaluate(() => document.documentElement.scrollWidth)).toBe(width)
    expect(
      await p
        .locator('nav')
        .evaluate((n) => [...n.children].every((el) => el.clientWidth >= el.scrollWidth - 1)),
    ).toBe(true)
  }
})
test('imported video subtitles produce a combined dictation exercise with no backend', async ({
  page: p,
}) => {
  await p.goto('/#nghe-chep')
  await click(p, 'Thêm phim')
  await p.getByLabel('Phim hoặc âm thanh').setInputFiles('tests/test-clip.mp4')
  await p.getByLabel('Phụ đề tiếng Anh').setInputFiles({
    name: 'test.srt',
    mimeType: 'text/plain',
    buffer: Buffer.from(
      '1\n00:00:00,010 --> 00:00:00,960\nCould I get\n\n2\n00:00:00,960 --> 00:00:02,000\nan iced latte please?',
    ),
  })
  await click(p, 'Tạo bài luyện')
  await expect(p.locator('.filmSelect')).toContainText('test-clip')
  await click(p, 'Phát đoạn nghe')
  await expect(button(p, 'Tạm dừng')).toBeVisible()
  await p.locator('#dictText').fill('Could I get iced latte please?')
  await click(p, 'Chấm điểm')
  await expect(p.locator('.scoreRing')).toHaveText('86%')
  await expect(p.locator('.edits .missing')).toHaveText('+ an')
})
async function mockPlayer(p) {
  await p.route('https://www.youtube.com/iframe_api', (route) =>
    route.fulfill({
      contentType: 'text/javascript',
      body: `
 window.YT={Player:class {
  constructor(node,opts){this.opts=opts;node.textContent='Embedded player';setTimeout(()=>opts.events.onReady({target:this}),0)}
  cueVideoById(x){window.cue=x}
  playVideo(){this.opts.events.onStateChange({target:this,data:1})}
  pauseVideo(){this.opts.events.onStateChange({target:this,data:2})}
  getCurrentTime(){return window.position}
  seekTo(t){window.position=t;}
  setPlaybackRate(r){window.speed=r}
  destroy(){}
 }}
 window.onYouTubeIframeAPIReady()`,
    }),
  )
}
test('YouTube pasted transcript, segment start/stop, score and switch to word practice', async ({
  page: p,
}) => {
  await mockPlayer(p)
  await p.goto('/#nghe-chep')
  await click(p, 'YouTube')
  await p.getByLabel('Link YouTube').fill(sample)
  await click(p, 'Nhập phụ đề')
  await p.locator('dialog textarea').fill(timed)
  await click(p, 'Dùng bản chép lời')
  await click(p, 'Phát đoạn')
  await expect.poll(() => p.evaluate(() => window.position)).toBe(62)
  await p.evaluate(() => (window.position = 69))
  await expect(button(p, 'Phát đoạn')).toBeVisible()
  await expect(p.locator('.dictMain')).not.toContainText('What can')
  await p.locator('#dictText').fill('what can i do for you would you mind if i sat down')
  await click(p, 'Chấm điểm')
  await expect(p.locator('.scoreRing')).toHaveText('100%')
  await click(p, 'Theo phim')
  await expect(p.locator('.sentence')).toContainText('What can I do for you?')
  await click(p, 'Từ')
  await click(p, 'can')
  await click(p, 'Phát đoạn')
  await expect.poll(() => p.evaluate(() => window.position)).toBeGreaterThan(62)
  await expect(p.getByRole('link', { name: 'Tải đoạn WAV' })).toHaveCount(0)
})
test('public Youtube link via configured Gemini sends only clean URL and selected two minutes', async ({
  page: p,
}) => {
  await mockPlayer(p)
  let body
  await p.route('https://generativelanguage.googleapis.com/**', (route) => {
    body = route.request().postDataJSON()
    return route.fulfill({
      json: {
        candidates: [
          {
            content: {
              parts: [
                {
                  text: JSON.stringify({
                    rows: [
                      { start: 1, end: 3, text: 'Hello.' },
                      { start: 3, end: 7, text: 'Good morning.' },
                    ],
                  }),
                },
              ],
            },
          },
        ],
      },
    })
  })
  await p.goto('/#nghe-chep')
  await click(p, 'YouTube')
  await p.getByLabel('Link YouTube').fill(sample + '&foo=private')
  await click(p, 'Cài đặt Gemini')
  await p.locator('#key').fill('fake-key')
  await p.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(p, 'Lưu cài đặt')
  await click(p, 'Tạo bài với Gemini')
  await expect(button(p, 'Phát đoạn')).toBeEnabled()
  const part = body.contents[0].parts[0]
  expect(part.fileData.fileUri).toBe('https://www.youtube.com/watch?v=' + videoId)
  expect(part.videoMetadata).toEqual({ startOffset: '62s', endOffset: '182s' })
  await expect.poll(() => p.evaluate(() => window.cue.startSeconds)).toBe(63)
})
test('portable dictation includes offline recordings', async ({ page: p }) => {
  test.skip(!process.env.PORTABLE)
  await p.route('**/*', (route) =>
    route.request().isNavigationRequest()
      ? route.fulfill({ body: readFileSync('Speakly.html'), contentType: 'text/html; charset=utf-8' })
      : route.abort(),
  )
  await p.goto('/#nghe-chep')
  await click(p, 'Phát đoạn nghe')
  await expect(button(p, 'Tạm dừng')).toBeVisible()
})

test('opted-in YouTube subtitles reopen at the matching line after reload', async ({ page: p }) => {
  await mockPlayer(p)
  await p.goto('/#thu-vien')
  await click(p, 'YouTube')
  await p.getByLabel('Link YouTube').fill(sample)
  await click(p, 'Nhập phụ đề')
  await p.locator('dialog textarea').fill(timed)
  await p.getByLabel('Lưu vào thư viện trên thiết bị').check()
  await p.getByLabel('Tên trong thư viện').fill('Weekend Talk')
  await click(p, 'Dùng bản chép lời')
  await expect(p.getByText('Đã lưu vào thư viện.')).toBeVisible()
  await click(p, 'Thư viện')
  await p.reload()
  await expect(p.locator('.openMovie').filter({ hasText: 'Weekend Talk' })).toBeVisible()
  await p.getByLabel('Tìm trong thư viện').fill('would you mind')
  await p.locator('.searchMatch').filter({ hasText: 'Weekend Talk' }).click()
  await expect(p.locator('.sentence')).toContainText('Would you mind if I sat down?')
  await click(p, 'Phát đoạn')
  // Sentence mode includes a 60 ms lead-in for the first sound.
  await expect.poll(() => p.evaluate(() => window.position)).toBeCloseTo(64 - 0.06, 3)
})

test('library finds a speaking topic by its accented or unaccented name', async ({ page: p }) => {
  await p.goto('/#thu-vien')
  await p.getByLabel('Lọc theo nguồn').selectOption('lessons')
  const search = p.getByLabel('Tìm trong thư viện')
  const latte = p.locator('.searchMatch').filter({ hasText: 'Could I get an iced latte, please?' })
  for (const query of ['cà phê', 'ca phe']) {
    await search.fill(query)
    await expect(latte).toContainText('Tại quán cà phê')
  }
  await latte.click()
  await expect(p.locator('body')).toContainText('Could I get an iced latte, please?')
})
