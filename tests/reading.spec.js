import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { pooled, clearPools } from '../src/quota.js'
import { readKeys, formatEnv } from '../src/env.js'
const btn = (p, name) => p.getByRole('button', { name, exact: true })
const click = (p, name) => btn(p, name).click()
const dummy = [
  'GEMINI_API_KEY_1=AQ.dummyA',
  'GEMINI_API_KEY_2=AQ.dummyB',
  'GROQ_API_KEY_1=gsk_dummyA',
  'GROQ_API_KEY_2=gsk_dummyB',
  '',
].join('\n')
async function keys(p, provider) {
  await click(p, 'Giọng AI và tệp khóa')
  await p
    .getByLabel('Nạp tệp khóa')
    .setInputFiles({ name: '.env', mimeType: 'text/plain', buffer: Buffer.from(dummy) })
  const d = p.getByRole('dialog')
  await expect(d).toContainText('Groq · 2 key')
  await d.getByLabel('Giọng đọc mặc định').selectOption(provider)
  const dl = p.waitForEvent('download')
  await click(p, 'Tải tệp khóa')
  expect(readFileSync(await (await dl).path(), 'utf8')).toBe(dummy)
  await d.getByRole('checkbox', { name: /Tôi đã kiểm tra/ }).check()
  await click(p, 'Dùng cấu hình này')
}
const wav = Buffer.alloc(8044)
wav.write('RIFF')
wav.writeUInt32LE(8036, 4)
wav.write('WAVEfmt ', 8)
wav.writeUInt32LE(16, 16)
wav.writeUInt16LE(1, 20)
wav.writeUInt16LE(1, 22)
wav.writeUInt32LE(8000, 24)
wav.writeUInt32LE(16000, 28)
wav.writeUInt16LE(2, 32)
wav.writeUInt16LE(16, 34)
wav.write('data', 36)
wav.writeUInt32LE(8000, 40)
test('env ignores unknown names, values for the other service and duplicate keys', () => {
  const value = readKeys(
    dummy + 'GEMINI_API_KEY_3=gsk_wrong\nGROQ_API_KEY_4=gsk_dummyA\nPASSWORD=secret',
  )
  expect(formatEnv(value)).toBe(dummy)
})
test('rotation honors shared 429 delays and independent providers, tries at most one alternative', async () => {
  clearPools()
  const config = { groq: ['a', 'b', 'c'], groqConfirmed: true }
  const sent = []
  const send = (k) => {
    sent.push(k)
    return new Response('{}', { status: 429, headers: { 'retry-after': '30' } })
  }
  await expect(pooled(config, 'Groq', 'shared', send)).rejects.toThrow('30 giây')
  await expect(pooled(config, 'Groq', 'shared', send)).rejects.toThrow('Hãy chờ')
  expect(sent).toEqual(['a'])
  await expect(pooled({ ...config, groqSeparate: true }, 'Groq', 'independent', send)).rejects.toThrow()
  expect(sent).toEqual(['a', 'a', 'b'])
  await pooled({ ...config, groqSeparate: true }, 'Groq', 'independent', (k) => {
    sent.push(k)
    return new Response('{}')
  })
  expect(sent.at(-1)).toBe('c')
})
test('passages play both the example and learner, then switch to custom text on mobile', async ({
  page: p,
}) => {
  await p.setViewportSize({ width: 375, height: 812 })
  await p.addInitScript(() => {
    window.sources = []
    const audio = window.Audio
    window.Audio = class extends audio {
      constructor(s) {
        super(s)
        window.sources.push(s)
      }
    }
  })
  await p.goto('/#luyen-doc')
  await click(p, 'Từng câu')
  await click(p, 'Câu tiếp')
  await click(p, 'Ghi âm')
  await expect(btn(p, 'Dừng ghi âm')).toBeVisible()
  await p.waitForTimeout(1100)
  await click(p, 'Dừng ghi âm')
  await click(p, 'Nghe mẫu rồi nghe lại')
  await expect
    .poll(() => p.evaluate(() => window.sources))
    .toEqual(['/audio/reading/0-1.mp3', expect.stringMatching(/^blob:/)])
  await p.getByLabel('Văn bản riêng').fill('Hello there. Please call me back.')
  await click(p, 'Dùng đoạn này')
  await expect(p.locator('.passage button')).toHaveCount(2)
  await click(p, 'Please call me back.')
  await expect(p.locator('.lineControl')).toContainText('2/2')
  expect(await p.evaluate(() => document.documentElement.scrollWidth)).toBe(375)
})
test('Groq Orpheus chunks text, rotates keys and caches playback. Gemini Transcribe 1 checks without the answer', async ({
  page: p,
}) => {
  const sent = []
  await p.route('https://api.groq.com/**', (r) => {
    const req = r.request()
    sent.push([req.headers().authorization, req.postDataJSON()])
    return r.fulfill({ contentType: 'audio/wav', body: wav })
  })
  await p.goto('/#luyen-doc')
  await keys(p, 'groq')
  await click(p, 'Nghe mẫu')
  await expect(btn(p, 'Dừng phát')).toBeVisible()
  await click(p, 'Dừng phát')
  expect(sent.length).toBeGreaterThan(1)
  expect(sent[0][0]).not.toBe(sent[1][0])
  expect(
    sent.every(([, v]) => v.input.length <= 200 && v.model === 'canopylabs/orpheus-v1-english'),
  ).toBe(true)
  const count = sent.length
  await click(p, 'Nghe mẫu')
  await click(p, 'Dừng phát')
  expect(sent).toHaveLength(count)
  await p.getByLabel('Văn bản riêng').fill('I like black tea.')
  await click(p, 'Dùng đoạn này')
  await click(p, 'Ghi âm')
  await expect(btn(p, 'Dừng ghi âm')).toBeVisible()
  await p.waitForTimeout(1100)
  await click(p, 'Dừng ghi âm')
  await p.route('https://generativelanguage.googleapis.com/**', (r) => {
    const data = r.request().postDataJSON()
    expect(data.model).toBe('gemini-transcribe-1')
    expect(data.input).toHaveLength(1)
    expect(data.input[0].type).toBe('audio')
    expect(data.generation_config.transcription_config.mode.type).toBe('verbatim')
    expect(JSON.stringify(data)).not.toContain('black tea')
    return r.fulfill({
      json: {
        steps: [
          {
            content: [
              {
                text: 'I like green tea.',
                annotations: [
                  { type: 'word_info', text: 'green', start_offset: '0.25s', end_offset: '0.7s' },
                ],
              },
            ],
          },
        ],
      },
    })
  })
  await click(p, 'Kiểm tra từ đã đọc')
  await expect(p.locator('.readingDiff')).toContainText('3/4')
  await p.getByText('Nghe lại từng từ bạn nói').click()
  await click(p, 'green')
  await expect(p.locator('.readingDiff')).toContainText('75%')
  await expect(p.locator('.readingDiff ins')).toHaveText('black')
  await p.locator('.missedCards summary').click()
  await click(p, 'Tạo flashcard')
  await p.getByLabel('Nghĩa tiếng Việt').fill('màu đen')
  await click(p, 'Lưu thẻ')
  const card = await p.evaluate(() => JSON.parse(localStorage.getItem('speakly-flashcards')).cards[0])
  expect(card).toMatchObject({ front: 'black', back: 'màu đen', example: 'I like black tea.' })
  expect(await p.evaluate(() => JSON.stringify(localStorage))).not.toContain('dummy')
})
test('Hydrogen interview follow-up is read automatically by Gemini TTS', async ({ page: p }) => {
  const voice = []
  let url
  await p.route('https://generativelanguage.googleapis.com/**', (r) => {
    const req = r.request()
    if (req.url().endsWith('interactions')) {
      voice.push(req.postDataJSON())
      return r.fulfill({
        json: { steps: [{ content: [{ type: 'audio', data: wav.toString('base64') }] }] },
      })
    }
    url = req.url()
    const feedback = { usage: 'OK', content: 'Good', reply: 'What happened next?' }
    return r.fulfill({
      json: { candidates: [{ content: { parts: [{ text: JSON.stringify(feedback) }] } }] },
    })
  })
  await p.goto('/#phong-van')
  await keys(p, 'gemini')
  await click(p, 'Nhập câu trả lời')
  await p.locator('.answer textarea').fill('I led a team of five.')
  await click(p, 'Nhận xét với Gemini hoặc Groq')
  await click(p, 'Luyện câu hỏi tiếp nối')
  expect(url).toContain('gemini-4-hydrogen:generateContent')
  await expect.poll(() => voice.length).toBe(1)
  expect(voice[0].model).toBe('gemini-3.8-flash-lite-tts')
  expect(voice[0].input[0].content[0].text).toBe('What happened next?')
  expect(JSON.stringify(voice)).not.toContain('team of five')
})
test('Orpheus key preference survives environment import and export while the assistant retains the whole pool', () => {
  const data = dummy + 'GROQ_TTS_KEY_INDEX=2\n'
  const config = readKeys(data)
  expect(config.orpheus).toBe(2)
  expect(config.groq).toHaveLength(2)
  expect(formatEnv(config)).toBe(data)
})

test('live uses a scoped token, shows partial speech and keeps only final recognition', async ({
  page: p,
}) => {
  await p.addInitScript(() => {
    window.realtime = []
    window.WebSocket = class {
      constructor(url) {
        window.socketURL = url
        this.readyState = 1
        setTimeout(() => this.onopen(), 5)
      }
      send(data) {
        const payload = JSON.parse(data)
        window.realtime.push(payload)
        const reply = (o) => this.onmessage({ data: JSON.stringify(o) })
        if (payload.setup) reply({ setupComplete: {} })
        if (payload.realtimeInput?.audio)
          reply({ serverContent: { interimInputTranscription: { text: 'I like' } } })
        if (payload.realtimeInput?.audioStreamEnd)
          reply({ serverContent: { inputTranscription: { text: 'I like tea.' } } })
      }
      close() {
        this.readyState = 3
      }
    }
  })
  await p.route('https://generativelanguage.googleapis.com/**', (r) => {
    expect(r.request().url()).toContain('/auth_tokens')
    expect(r.request().postDataJSON().bidiGenerateContentSetup.model).toBe(
      'models/gemini-transcribe-live-1',
    )
    return r.fulfill({ json: { name: 'temporary-token' } })
  })
  await p.goto('/#luyen-doc')
  await keys(p, 'device')
  await p.getByLabel('Văn bản riêng').fill('I like tea.')
  await click(p, 'Dùng đoạn này')
  await click(p, 'Nhận diện trực tiếp · Google')
  await click(p, 'Ghi âm')
  await expect(p.locator('.liveText')).toHaveText('I like')
  await p.waitForTimeout(1100)
  await click(p, 'Dừng ghi âm')
  await expect(p.locator('.readingDiff')).toContainText('3/3')
  await expect(p.locator('.readingDiff')).toContainText('100%')
  expect(await p.evaluate(() => window.socketURL)).not.toContain('AQ.')
  expect(await p.evaluate(() => window.realtime[1].realtimeInput.audio.mimeType)).toBe(
    'audio/pcm;rate=16000',
  )
})

test('guide follows current screen, limits context, blocks secrets, handles 429 and points to controls', async ({
  page: p,
}) => {
  const payloads = []
  await p.route('https://api.groq.com/**', (route) => {
    payloads.push(route.request().postDataJSON())
    if (payloads.length === 1)
      return route.fulfill({ json: { choices: [{ message: { content: 'Bấm Nghe mẫu trước nhé.' } }] } })
    return route.fulfill({ status: 429, headers: { 'Retry-After': '30' }, json: {} })
  })
  await p.goto('/#luyen-doc')
  await keys(p, 'device')
  await p.getByLabel('Văn bản riêng').fill('My private story.')
  await click(p, 'Dùng đoạn này')
  await click(p, /^Trợ lý(?: ảo)? Speakly$/)
  const ask = async (question) => {
    await p.getByLabel('Hỏi trợ lý').fill(question)
    await click(p, 'Gửi câu hỏi')
  }
  await ask('gsk_dummySecret')
  await expect(p.locator('.guideLog')).toContainText('đã chặn')
  expect(payloads).toHaveLength(0)
  await ask('Tôi nên bấm vào đâu?')
  await expect(p.locator('.guideLog')).toContainText('Bấm Nghe mẫu trước nhé.')
  expect(payloads[0].model).toBe('qwen/qwen3.8-27b')
  expect(payloads[0].messages[0].content).toContain('Màn hình hiện tại: Luyện đọc')
  expect(JSON.stringify(payloads)).not.toMatch(/dummy|private story/)
  const { promise: waitForInterview, resolve: releaseInterview } = Promise.withResolvers()
  await p.route(/\/(?:src\/Interview\.jsx|assets\/Interview-[\w-]+\.js)(?:\?.*)?$/, async route => {
    await waitForInterview
    await route.continue()
  })
  await click(p, 'Hôm nay')
  try {
    await click(p, 'Phỏng vấn')
    await expect(p.locator('.guideState')).toContainText('Phỏng vấn')
    await expect(p.locator('.guideState').getByRole('status')).toHaveText('Đang tải…')
    const input = p.getByLabel('Hỏi trợ lý')
    await input.fill('Tiếp theo?')
    await input.press('Enter')
    await expect(btn(p, 'Gửi câu hỏi')).toBeDisabled()
    await expect(input).toHaveValue('Tiếp theo?')
    expect(payloads).toHaveLength(1)
  } finally {
    releaseInterview()
  }
  await expect(p.locator('.guideLog')).toContainText('Sổ tay trên máy')
  expect(payloads).toHaveLength(2)
  expect(payloads[1].messages[0].content).toContain('Màn hình hiện tại: Phỏng vấn')
  await click(p, 'Thiết lập phỏng vấn')
  await expect(p.locator('.interviewConfig.guided')).toBeVisible()
  await click(p, 'Cài đặt AI')
  await click(p, /^Trợ lý(?: ảo)? Speakly$/)
  await click(p, 'Cấu hình nhiều key')
  await expect(p.locator('dialog .keyOpen.guided')).toBeVisible()
})

test('roleplay completes an offline custom session in three turns', async ({ page: p }) => {
  await p.setViewportSize({ width: 375, height: 830 })
  await p.goto('/#hoi-thoai')
  await click(p, 'Nhập vai theo mục tiêu')
  await p.getByText('Tự tạo tình huống', { exact: true }).click()
  await p.getByLabel('Mục tiêu của bạn').fill('Borrow a book')
  await p.getByRole('textbox', { name: 'Vai của người đối thoại' }).fill('Librarian')
  await p.getByLabel('Câu mở đầu bằng tiếng Anh').fill('How can I help you?')
  await p.getByLabel('Số lượt').selectOption('3')
  await click(p, 'Bắt đầu')
  for (const [i, answer] of ['I need a book.', 'A guide to astronomy.', 'Tomorrow is good.'].entries()) {
    await click(p, 'Nhập câu trả lời')
    await p.locator('.answer textarea').fill(answer)
    await click(p, i === 2 ? 'Xem tổng kết' : 'Lượt tiếp theo')
  }
  await expect(p.locator('.roleplayRecap')).toContainText('3/3 lượt đã trả lời')
  await expect(p.locator('.roleplayRecap')).toContainText('I need a book.')
  expect(await p.evaluate(() => document.documentElement.scrollWidth)).toBe(375)
})

test('pasted env lines can end in a continuation slash', () => {
  expect(readKeys(dummy.trim().split('\n').join('\\\n') + '\nGROQ_TTS_KEY_INDEX=2')).toEqual({
    gemini: ['AQ.dummyA', 'AQ.dummyB'],
    groq: ['gsk_dummyA', 'gsk_dummyB'],
    orpheus: 2,
  })
})
