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
  loadVideoById(x){window.playing=x;window.position=x.startSeconds;this.playVideo()}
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

test('pick a scene during a scan, keep its playback, then grade and jump to the source line', async ({ page: p }) => {
  await mockPlayer(p)
  // Ten words per cue. The second batch includes the last 30s of the first.
  const line = (i) => `Please tell me about the bright station called harbor ${i}.`
  const captions = Array.from({ length: 2010 }, (_, i) => `${clock(i * 4)} ${line(i)}`).join('\n')
  const later = Promise.withResolvers()
  let requests = 0
  await p.route('https://generativelanguage.googleapis.com/**', async (route) => {
    const batch = ++requests
    if (batch === 2) await later.promise
    // Quality-ranked first response, then a newly found scene before the selected one.
    const ranges = batch === 1 ? [[1998, 2000], [1, 3]] : [[1, 3], [9, 11]]
    return route.fulfill({
      json: { candidates: [{ content: { parts: [{ text: JSON.stringify({ ranges }) }] } }] },
    })
  })
  await p.goto('/#nghe-chep')
  await click(p, 'YouTube')
  await p.getByLabel('Link YouTube').fill(sample)
  await click(p, 'Tự tạo với Gemini')
  await click(p, 'Cài đặt Gemini')
  await p.locator('#key').fill('AQ.mockOnly')
  await p.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(p, 'Lưu cài đặt')
  await click(p, 'Nhập phụ đề')
  await p.locator('dialog textarea').fill(captions)
  await click(p, 'Dùng bản chép lời')
  await click(p, 'Chia đoạn bằng AI')

  const picker = p.getByRole('region', { name: 'Cảnh AI đã chọn' })
  const rows = picker.getByRole('button')
  const current = picker.locator('[aria-current="true"]')
  const answer = p.locator('#dictText')
  await expect(rows).toHaveCount(2)
  await expect(current).toContainText('00:00 – 00:12')
  await expect(rows.nth(1)).toContainText('2:13:08 – 2:13:20')
  await expect(rows.nth(1)).toContainText('12 giây')
  await expect(p.locator('.dictation')).not.toContainText('bright station')
  await p.setViewportSize({ width: 320, height: 740 })
  await click(p, 'Chọn cảnh · 1/2')
  await expect(rows.first()).toBeFocused()
  await rows.nth(1).press('Enter')
  await expect(p.locator('.filmLabel')).toContainText('2:13:08')
  await p.locator('.dictTrim summary').click()
  const trim = p.locator('.dictTrim input').first()
  await trim.press('ArrowRight')
  await click(p, 'Phát đoạn')
  await answer.fill('Not the answer')
  await expect.poll(() => p.evaluate(() => window.playing)).toEqual({
    videoId, startSeconds: 7988.1, endSeconds: 8000,
  })
  later.resolve()
  await expect(rows).toHaveCount(4)
  await expect(current).toContainText('Cảnh 3')
  await expect(current).toContainText('2:13:08 – 2:13:20')
  await expect(button(p, 'Dừng phát')).toBeVisible()
  await expect(trim).toHaveValue('0.1')
  await expect(answer).toHaveValue('Not the answer')
  expect(await picker.evaluate((node) => node.scrollWidth <= node.clientWidth)).toBe(true)
  await current.click()
  await expect(answer).toHaveValue('Not the answer')
  await click(p, 'Chấm điểm')
  await expect(p.locator('.script')).toContainText(line(1997))
  await click(p, 'Đoạn tiếp')
  await expect(current).toContainText('Cảnh 4')
  await click(p, 'Đổi đoạn')
  await expect(current).toContainText('Cảnh 1')
  await p.locator('.dictMistakes button').click()
  await expect(current).toContainText('Cảnh 3')
  await click(p, 'Quay lại bài nghe')
  await expect(current).toContainText('Cảnh 1')
  await click(p, 'Dùng đoạn gốc')
  await expect(current).toHaveCount(0)
  await expect(p.locator('.dictTrim')).toHaveCount(0)
  await rows.nth(2).click()
  expect(requests).toBe(2)
  await answer.fill([1997, 1998, 1999].map(line).join(' '))
  await click(p, 'Chấm điểm')
  await expect(p.locator('.scoreRing')).toHaveText('100%')
  await expect(p.locator('.dictMistakes button')).toHaveCount(0)
  await click(p, 'Luyện nói câu 2')
  await expect(p.locator('.sentence')).toContainText(line(1998))
})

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
  await click(p, 'Tự tạo với Gemini')
  await click(p, 'Cài đặt Gemini')
  await p.locator('#key').fill('AQ.fake-key')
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

async function startSceneScan(page, waitForResult) {
  await mockPlayer(page)
  await page.route('https://generativelanguage.googleapis.com/**', async route => {
    await waitForResult
    await route.fulfill({
      json: { candidates: [{ content: { parts: [{ text: '{"ranges":[[1,3]]}' }] } }] },
    })
  })
  await page.goto('/')
  await click(page, 'YouTube')
  await page.getByLabel('Link YouTube').fill(sample)
  await click(page, 'Tự tạo với Gemini')
  await click(page, 'Cài đặt Gemini')
  await page.locator('#key').fill('AQ.mockOnly')
  await page.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(page, 'Lưu cài đặt')
  await click(page, 'Nhập phụ đề')
  await page.locator('dialog textarea').fill([
    '0:00 Please tell me how you made it.',
    '0:04 Would you like to see my kitchen?',
    '0:08 I really would love to visit it.',
    '0:12 Let us get started right away.',
  ].join('\n'))
  await click(page, 'Dùng bản chép lời')
  await click(page, 'Chia đoạn bằng AI')
}

for (const switchMode of [false, true]) {
  test('the first scan result preserves a newer draft ' + (switchMode ? 'after changing modes' : 'in place'), async ({ page }) => {
    const pending = Promise.withResolvers()
    await startSceneScan(page, pending.promise)
    if (switchMode) await click(page, 'Một câu')
    await page.locator('#dictText').fill('My answer in progress')
    pending.resolve()
    await expect(page.getByRole('region', { name: 'Cảnh AI đã chọn' }).getByRole('button')).toHaveCount(1)
    await expect(button(page, switchMode ? 'Một câu' : 'Hội thoại')).toHaveAttribute('aria-pressed', 'true')
    await expect(page.locator('#dictText')).toHaveValue('My answer in progress')
    await expect(page.locator('.dictTrim')).toHaveCount(0)
  })
}

test('Home and Review agree on the last dictation mistake before and after correction', async ({ page }) => {
  await startSceneScan(page)
  await expect(page.locator('.dictTrim')).toHaveCount(1)
  await page.locator('#dictText').fill('oops')
  await click(page, 'Chấm điểm')
  const retry = page.locator('.dictMistakes button')
  await expect(retry).toHaveCount(1)
  await page.getByLabel('Nguồn âm thanh').selectOption('all')
  await expect(retry).toHaveCount(1)
  await click(page, 'Hôm nay')
  await click(page, '1 mục cần ôn')
  await expect(button(page, '1 đoạn nghe chép')).toBeVisible()
  await click(page, 'Ôn tập')
  await click(page, '1 đoạn nghe chép')
  await expect(page).toHaveURL(/#nghe-chep\/on-loi$/)
  await expect(page.getByRole('heading', { name: 'Ôn lỗi nghe chép' })).toBeFocused()
  await retry.click()
  await expect(page.locator('.dictTrim')).toHaveCount(1)
  await page.locator('#dictText').fill('Please tell me how you made it. Would you like to see my kitchen? I really would love to visit it.')
  await click(page, 'Chấm điểm')
  await expect(retry).toHaveCount(0)
  await click(page, 'Ôn tập')
  await expect(page.locator('.dueToday')).toHaveText('Không có bài đến hạn. Học bài mới nhé.')
  await click(page, 'Hôm nay')
  await expect(page.locator('[data-resume-bar]')).toHaveAttribute('data-kind', 'position')
})

for (const allowed of [false, true]) {
  test('hosted YouTube import uses the worker caption permission: ' + allowed, async ({ page }) => {
    const origin = 'https://speakly-redesign.vigilanthibiscus32.chatgpt.site'
    await page.routeWebSocket('**/*', socket => socket.close())
    await page.route(origin + '/**', async route => {
      const { pathname, search } = new URL(route.request().url())
      if (pathname === '/__speakly/config')
        return route.fulfill({ json: { gemini: Number(allowed), groq: 0, geminiRender: allowed, managedSignIn: !allowed } })
      if (pathname.startsWith('/__speakly/')) return route.fulfill({ status: 403 })
      return route.fulfill({ response: await page.request.get(pathname + search) })
    })
    await page.goto(origin)
    if (allowed) await expect(button(page, 'Cài đặt AI')).toHaveAttribute('title', 'Đã nạp cấu hình cá nhân')
    else {
      await click(page, 'Cài đặt AI')
      await expect(page.getByRole('link', { name: 'Đăng nhập bằng ChatGPT' })).toBeVisible()
      await page.keyboard.press('Escape')
    }
    await click(page, 'YouTube')
    await expect(page.locator('.ytForm .switch .selected')).toHaveText(allowed ? 'Lấy phụ đề có sẵn' : 'Nhập phụ đề')
    await expect(button(page, 'Lấy phụ đề có sẵn')).toHaveCount(Number(allowed))
  })
}
