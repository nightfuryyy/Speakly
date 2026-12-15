import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { clock, parseSubs, joinFragments } from '../src/subtitles'
const button = (p, name) => p.getByRole('button', { name, exact: true })
const click = (p, name) => button(p, name).click()
const selected = (p) => p.locator('.sentence [aria-pressed=true]')
const srt =
  '1\r\n00:00:00,080 --> 00:00:01,300\r\n<i>Could I get</i>\r\n\r\n2\r\n00:00:01,300 --> 00:00:02,100\r\nan iced latte, please?'
const vtt =
  'WEBVTT\n\n00:00.080 --> 00:02.100 align:start\nCould <00:00.310>I <00:00.420>get <00:00.700>an <00:00.800>iced <00:01.300>latte, <00:01.750>please?'
async function attach(p, media, sub, name = 'movie.srt') {
  await click(p, 'Thêm phim')
  await p.getByLabel('Phim hoặc âm thanh').setInputFiles(media)
  await p
    .getByLabel('Phụ đề tiếng Anh')
    .setInputFiles({ name, mimeType: 'text/plain', buffer: Buffer.from(sub) })
  await click(p, 'Tạo bài luyện')
}
async function clip(p) {
  const url = await p.getByRole('link', { name: 'Tải đoạn WAV' }).getAttribute('href')
  const bytes = await p.evaluate(async (u) => {
    const data = await (await fetch(u)).arrayBuffer()
    const d = new DataView(data)
    const pcm = new Int16Array(data, 44)
    return {
      samples: pcm.length,
      peak: pcm.reduce((n, x) => Math.max(n, Math.abs(x)), 0),
      rate: d.getUint32(24, true),
      header: String.fromCharCode(...new Uint8Array(data, 0, 4)),
    }
  }, url)
  expect(bytes.header).toBe('RIFF')
  expect(bytes.peak).toBeGreaterThan(0)
  return bytes.samples / bytes.rate
}
test('English SRT, inline WebVTT word timestamps, multi sentence cues and markup', () => {
  expect(parseSubs(srt).map((c) => c.text)).toEqual(['Could I get', 'an iced latte, please?'])
  expect(parseSubs(vtt)[0].words[4]).toEqual({ word: 'iced', start: 0.8, end: 1.3, estimated: false })
  expect(parseSubs('00:10:00,00 --> 00:10:03,02\n[door] Hello! How are you?')).toHaveLength(2)
  expect(() => parseSubs('1\n00:00:03,000 --> 00:00:01,000\nHello')).toThrow()
  const joined = joinFragments(parseSubs(srt))
  expect(joined).toHaveLength(1)
  expect(joined[0].text).toBe('Could I get an iced latte, please?')
  expect(joined[0].words[3].start).toBe(1.3)
  expect(joinFragments(parseSubs(srt.replace('an iced', '- an iced')))).toHaveLength(2)
  expect(clock(3723.45, true)).toBe('1:02:03.45')
})
test('cinema selection, playback, looping, trim, WAV and search', async ({ page: p }) => {
  await p.goto('/')
  await click(p, 'Kho bài')
  await click(p, 'Theo phim')
  await expect(selected(p)).toHaveCount(8)
  const sentence = await clip(p)
  await click(p, 'Cụm từ')
  await expect(selected(p)).toHaveText(['would', 'you', 'mind'])
  const phrase = await clip(p)
  expect(phrase).toBeLessThan(sentence)
  await click(p, 'if')
  await click(p, 'sat')
  await expect(selected(p)).toHaveText(['if', 'I', 'sat'])
  await click(p, 'Từ')
  await click(p, 'mind')
  await expect(selected(p)).toHaveCount(1)
  const word = await clip(p)
  expect(word).toBeLessThan(phrase)
  await click(p, 'Lặp lại')
  await click(p, 'Nghe thoại gốc')
  await p.waitForTimeout(650)
  await click(p, 'Dừng phát')
  await p.locator('.editCut').click()
  await click(p, 'Cuối muộn hơn')
  expect(await clip(p)).toBeCloseTo(word + 0.05, 2)
  await click(p, 'Đặt lại mốc')
  expect(await clip(p)).toBeCloseTo(word, 2)
  await p.getByLabel('Chọn phim').selectOption('1')
  await p.getByLabel('Tìm lời thoại').fill('passports')
  await expect(p.locator('.lines button')).toHaveCount(1)
  await expect(p.locator('.sentence')).toContainText('passports')
  await click(p, 'Câu tiếp')
  await expect(p.locator('.sentence')).toContainText('chance')
})
test('import a video locally with SRT, revise sync and replace with timestamped VTT', async ({
  page: p,
}) => {
  const posts = []
  p.on('request', (r) => {
    if (r.method() === 'POST') posts.push(r.url())
  })
  await p.goto('/')
  await click(p, 'Kho bài')
  await click(p, 'Theo phim')
  await attach(p, 'tests/test-clip.mp4', 'bad')
  await expect(p.getByRole('alert')).toContainText('Không tìm thấy lời thoại')
  await click(p, 'Đóng')
  await attach(p, 'tests/test-clip.mp4', srt)
  await expect(p.locator('.sentence')).toHaveText('Could I get')
  expect(await clip(p)).toBeCloseTo(1.34, 2)
  await click(p, 'Từ')
  await expect(p.locator('.editCut')).toContainText('ước lượng')
  await p.getByLabel('Độ lệch phụ đề').fill('90')
  await click(p, 'Áp dụng')
  await expect(p.getByRole('alert')).toContainText('nằm ngoài tệp âm thanh')
  await p.getByLabel('Độ lệch phụ đề').fill('-90')
  await click(p, 'Áp dụng')
  await p.locator('.uiLanguagePicker').selectOption('en')
  await expect(p.getByRole('alert')).toContainText('falls outside the audio file')
  await p.locator('.uiLanguagePicker').selectOption('vi')
  await p.getByLabel('Độ lệch phụ đề').fill('0')
  await click(p, 'Áp dụng')
  await expect(p.locator('.sentence')).toHaveText('Could I get')
  await attach(p, 'public/audio/0-0.mp3', vtt, 'sample.vtt')
  await click(p, 'iced')
  expect(await clip(p)).toBeCloseTo(0.536, 2)
  await expect(selected(p)).toHaveText('iced')
  await expect(p.locator('.editCut')).not.toContainText('ước lượng')
  await click(p, 'Hôm nay')
  await click(p, 'Hội thoại')
  await click(p, 'Kho bài')
  await click(p, 'Theo phim')
  await expect(p.locator('.sentence')).toContainText('iced')
  expect(posts).toHaveLength(0)
})
test('Gemini comparison only includes selected audio on opt-in', async ({ page: p }) => {
  const requests = []
  await p.route('https://generativelanguage.googleapis.com/**', async (route) => {
    if (route.request().url().endsWith('interactions')) {
      const body = route.request().postDataJSON()
      expect(body.model).toBe('gemini-transcribe-1')
      expect(body.input).toHaveLength(1)
      expect(body.input[0].type).toBe('audio')
      expect(Buffer.from(body.input[0].data, 'base64').subarray(0, 4).toString()).toBe('RIFF')
      return route.fulfill({ json: { steps: [{ content: [{ text: 'would you mind' }] }] } })
    }
    requests.push(route.request().postDataJSON().contents[0].parts)
    await route.fulfill({
      json: {
        candidates: [
          {
            content: {
              parts: [
                {
                  text: JSON.stringify({
                    transcript: 'would you mind',
                    usage: 'OK',
                    pronunciation: 'Nhấn mind.',
                  }),
                },
              ],
            },
          },
        ],
      },
    })
  })
  await p.goto('/')
  await click(p, 'Cài đặt AI')
  await p.locator('#key').fill('AQ.fake')
  await p.getByRole('checkbox', { name: /Free Tier/ }).check()
  await click(p, 'Lưu cài đặt')
  await click(p, 'Kho bài')
  await click(p, 'Theo phim')
  await click(p, 'Cụm từ')
  for (const opt of [false, true]) {
    await click(p, 'Ghi âm')
    await expect(button(p, 'Dừng ghi âm')).toBeVisible()
    await p.waitForTimeout(1050)
    await click(p, 'Dừng ghi âm')
    await expect(p.locator('.compare input')).not.toBeChecked()
    if (opt) await p.locator('.compare input').check()
    await click(p, 'Nhận xét với Gemini')
    await expect(p.locator('.result')).toContainText('Nhấn mind')
    const parts = requests.at(-1)
    expect(parts[0].text).toContain('would you mind')
    expect(parts[0].text).not.toContain('sat down')
    const files = parts.filter((part) => part.inlineData)
    expect(files).toHaveLength(opt ? 2 : 1)
    if (opt) {
      const wav = Buffer.from(files[0].inlineData.data, 'base64')
      expect((wav.length - 44) / wav.readUInt32LE(28)).toBeCloseTo(await clip(p), 3)
    }
    await click(p, 'Ghi lại')
  }
})
test('portable cinema has embedded original audio and responsive layout', async ({ page: p }) => {
  test.skip(!process.env.PORTABLE)
  await p.route('**/*', (route) =>
    route.request().isNavigationRequest()
      ? route.fulfill({ body: readFileSync('Speakly.html'), contentType: 'text/html; charset=utf-8' })
      : route.abort(),
  )
  await p.goto('/')
  await click(p, 'Kho bài')
  await click(p, 'Theo phim')
  await expect(p.locator('.sentence')).toBeVisible()
  expect(await clip(p)).toBeGreaterThan(1)
  for (const width of [320, 375, 430, 540, 900, 935, 1280]) {
    await p.setViewportSize({ width, height: 790 })
    expect(await p.evaluate(() => document.body.scrollWidth)).toBe(width)
    expect(
      await p.locator('.lineStudio').evaluate((el) => el.scrollWidth - el.clientWidth),
    ).toBeLessThan(2)
  }
  await attach(p, 'tests/test-clip.mp4', srt)
  await expect(p.locator('.sentence')).toHaveText('Could I get')
  expect(await clip(p)).toBeCloseTo(1.34, 2)
})
