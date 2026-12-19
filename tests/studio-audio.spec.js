import { test, expect } from '@playwright/test'
import { dictation, song } from './helpers/studioAudio.js'

test('AI Studio creates playable dictation and a local original song without an audio provider', async ({ page }) => {
  const origin = 'http://127.0.0.1:4184'
  const requests = []
  await page.setViewportSize({ width: 320, height: 720 })
  await page.route(origin + '/**', async route => {
    const { pathname, search } = new URL(route.request().url())
    if (pathname === '/__speakly/config') return route.fulfill({ json: { gemini: 1, groq: 1, geminiRender: true } })
    if (pathname === '/__speakly/provider') {
      const request = route.request().postDataJSON()
      requests.push(request)
      const prompt = request.data.contents[0].parts[0].text
      const isSong = prompt.includes('four MIDI notes')
      const lesson = { title: isSong ? 'Bright Ideas' : 'A New Notebook',
        titleVi: isSong ? 'Ý tưởng sáng' : 'Một quyển vở mới', payload: isSong ? song : dictation }
      expect(prompt).toMatch(isSong ? /"?payload"?\s*:\s*\{\s*"lyrics"/ : /"?payload"?\s*:\s*\{\s*"segments"/)
      return route.fulfill({ json: { candidates: [{ content: { parts: [{ text: JSON.stringify(lesson) }] } }] } })
    }
    if (pathname.startsWith('/__speakly/')) return route.fulfill({ status: 404 })
    return route.fulfill({ response: await page.request.get(pathname + search) })
  })
  await page.addInitScript(() => {
    speechSynthesis.speak = utterance => { window.studioSpeech = utterance.text }
    window.studioAudioObject = null
    const play = HTMLMediaElement.prototype.play
    HTMLMediaElement.prototype.play = function (...args) {
      if (this.src.startsWith('blob:')) window.studioAudioObject = this
      return play.apply(this, args)
    }
  })
  await page.goto(origin)
  await page.getByRole('button', { name: 'Công cụ', exact: true }).click()
  await page.getByRole('button', { name: 'Tạo bài luyện với AI' }).click()
  const dialog = page.getByRole('dialog', { name: 'Tạo bài luyện với AI' })
  const type = dialog.getByLabel('Dạng bài')
  const topic = dialog.getByLabel('Bạn muốn luyện chủ đề nào?')
  const generate = dialog.getByRole('button', { name: 'Tạo bài', exact: true })
  await type.selectOption('dictation')
  await topic.fill('Một ngày đến lớp')
  await generate.click()
  await expect(dialog.getByRole('heading', { name: 'Một quyển vở mới' })).toBeVisible()
  await expect(dialog.getByText(dictation.segments[0], { exact: true })).toHaveCount(0)
  await dialog.getByRole('button', { name: 'Nghe đoạn này' }).click()
  await expect.poll(() => page.evaluate(() => window.studioSpeech)).toBe(dictation.segments[0])
  await dialog.getByRole('button', { name: 'Dừng phát' }).click()
  await page.evaluate(() => {
    window.previousStudioSpeech = window.speechSynthesis
    Object.defineProperty(window, 'speechSynthesis', { value: null, configurable: true })
  })
  await dialog.getByRole('button', { name: 'Nghe đoạn này' }).click()
  await expect(dialog.getByRole('alert')).toContainText('Không phát được âm thanh trên trình duyệt')
  await page.evaluate(() => Object.defineProperty(window, 'speechSynthesis', { value: window.previousStudioSpeech, configurable: true }))
  await dialog.getByLabel('Nhập những gì bạn nghe được').fill('please bring your new notebook')
  await dialog.getByRole('button', { name: 'Kiểm tra', exact: true }).click()
  await expect(dialog.getByText('100%', { exact: true })).toBeVisible()
  await expect(dialog.getByText(dictation.segments[0], { exact: true })).toBeVisible()
  await dialog.getByRole('button', { name: 'Đóng bài' }).click()
  await type.selectOption('song')
  await topic.fill('Cùng chia sẻ ý tưởng')
  await generate.click()
  await expect(dialog.getByRole('heading', { name: 'Ý tưởng sáng' })).toBeVisible()
  await expect(dialog.getByText('Không có giọng hát.', { exact: false })).toBeVisible()
  await dialog.getByRole('button', { name: 'Phát nhạc đệm' }).click()
  await expect.poll(() => page.evaluate(() => window.studioAudioObject?.duration || 0)).toBeGreaterThan(10)
  await dialog.getByRole('button', { name: 'Dừng phát' }).click()
  await dialog.getByLabel('Dòng 1/4 · Từ còn thiếu').fill('bright')
  await dialog.getByRole('button', { name: 'Kiểm tra', exact: true }).click()
  await expect(dialog.getByText('Đúng 1/4 từ', { exact: true })).toBeVisible()
  await dialog.getByRole('button', { name: 'Lưu bài' }).click()
  await expect(dialog.getByText('Đã lưu trên trình duyệt này.')).toBeVisible()
  expect(await dialog.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBeTruthy()
  expect(requests).toHaveLength(2)
  expect(JSON.stringify(requests)).not.toMatch(/inlineData|audio\/wav/)
})


test('Studio cannot obscure an active microphone or the stop button during a Live recording', async ({ page }) => {
  const origin = 'http://127.0.0.1:4184'
  await page.addInitScript(() => {
    window.liveFrames = 0
    window.WebSocket = class {
      constructor() { this.readyState = 1; setTimeout(() => this.onopen(), 15) }
      send(json) {
        const value = JSON.parse(json)
        if (value.setup) this.onmessage({ data: JSON.stringify({ setupComplete: {} }) })
        if (value.realtimeInput?.audio) window.liveFrames++
        if (value.realtimeInput?.audioStreamEnd) {
          this.onmessage({ data: JSON.stringify({ serverContent: { inputTranscription: { text: 'Hello there' }, turnComplete: true } }) })
        }
      }
      close() { this.readyState = 3 }
    }
  })
  await page.route(origin + '/**', async route => {
    const { pathname, search } = new URL(route.request().url())
    if (pathname === '/__speakly/config') return route.fulfill({ json: { gemini: 1, groq: 1, geminiRender: true } })
    if (pathname === '/__speakly/provider') return route.fulfill({ json: { liveTicket: 'e'.repeat(48) } })
    if (pathname.startsWith('/__speakly/')) return route.fulfill({ status: 404 })
    return route.fulfill({ response: await page.request.get(pathname + search) })
  })
  await page.goto(origin)
  const entry = page.getByRole('button', { name: 'Tạo bài luyện với AI' })
  await page.getByRole('button', { name: 'Nhận diện trực tiếp · Google' }).click()
  await page.getByRole('button', { name: 'Ghi âm', exact: true }).click()
  await expect.poll(() => page.evaluate(() => window.liveFrames)).toBeGreaterThan(0)
  await expect(entry).toBeDisabled()
  await expect(page.getByText('Dừng hoặc hủy ghi âm trước khi mở công cụ tạo bài.')).toBeVisible()
  await expect(page.getByRole('dialog', { name: 'Tạo bài luyện với AI' })).toHaveCount(0)
  await page.getByRole('button', { name: 'Dừng ghi âm', exact: true }).click()
  await expect(entry).toBeEnabled()
  const stopped = await page.evaluate(() => window.liveFrames)
  await entry.click()
  await expect(page.getByRole('dialog', { name: 'Tạo bài luyện với AI' })).toBeVisible()
  await expect.poll(() => page.evaluate(() => window.liveFrames)).toBe(stopped)
})
