import { test, expect } from '@playwright/test'
import { models } from '../src/gemini.js'

const button = (page, name) => page.getByRole('button', { name, exact: true })
const click = (page, name) => button(page, name).click()
const count = page => page.evaluate(() => window.aiCalls.length)

// Deliberately ignore AbortSignal to simulate a late transport/body reader.
// Even if the server keeps working, no stale result or retry may be applied.
async function start(page, hash, managed = false, recording = false) {
  await page.addInitScript(({ model }) => {
    const original = window.fetch
    window.aiCalls = []
    window.fetch = async (url, init) => {
      const address = String(url)
      const relay = address === '/__speakly/provider'
      if (!relay && !/^https:\/\/(generativelanguage\.googleapis|api\.groq)\.com\//.test(address))
        return original(url, init)
      if (address.includes('models?')) return Response.json({
        models: [{ name: 'models/' + model, supportedGenerationMethods: ['generateContent'] }],
      })
      const body = init.body instanceof FormData
        ? { model: init.body.get('model'), file: init.body.get('file')?.size > 44 }
        : JSON.parse(init.body)
      const data = relay ? body.data : body
      const endpoint = relay ? body.url : address
      return new Promise(resolve => {
        const call = {
          signal: init.signal, endpoint, data, at: Date.now(),
          invalidWord: () => resolve(Response.json({ text: 'Tea please.', words: [{ word: { malformed: true }, start: 0, end: 1 }] })),
          busy: () => resolve(Response.json({}, { status: 503 })),
          fail: status => resolve(Response.json({}, { status, headers: { 'Retry-After': '120' } })),
          complete: value => resolve(Response.json({
            choices: [{ message: { content: JSON.stringify(value) } }],
          })),
          delayBody: () => resolve({
            ok: true,
            json: () => new Promise(done => {
              call.finish = value => done({ candidates: [{ content: { parts: [{ text: JSON.stringify(value) }] } }] })
            }),
          }),
          region: (managed) => resolve(Response.json({
            error: managed ? { reason: 'region' } : {
              status: 'FAILED_PRECONDITION', message: 'User location is not supported for the API use.',
            },
          }, { status: 400, headers: managed ? { 'X-Speakly-Request-Id': '77343381-495d-41d4-9871-59d9453a4430' } : {} })),
          whisper: () => resolve(Response.json({ text: 'Tea please.', words: [{ word: 'Tea', start: 0, end: 0.25 }] })),
          transcript: () => resolve(Response.json({ steps: [{ content: [{ text: 'Tea please.' }] }] })),
        }
        window.aiCalls.push(call)
      })
    }
  }, { model: models[0] })
  if (managed) {
    // Serve the production client at its documented owner-only test
    // origin with synthetic slot counts, never touching personal.js/.env.
    const origin = 'http://127.0.0.1:4184'
    await page.route(origin + '/**', async route => {
      const { pathname: path, search } = new URL(route.request().url())
      if (path === '/__speakly/config') return route.fulfill({ json: { gemini: 2, groq: 2 } })
      if (path.startsWith('/__speakly/')) return route.fulfill({ status: 404 })
      return route.fulfill({ response: await page.request.get(path + search) })
    })
    await page.goto(origin + '/#' + hash)
    await expect(button(page, 'Cài đặt AI')).toHaveAttribute('title', 'Đã nạp cấu hình cá nhân')
    if (recording) {
      await click(page, 'Cài đặt AI')
      await page.getByLabel(/Tự chuyển bản ghi/).check()
      await click(page, 'Lưu cài đặt')
    }
    return
  }
  await page.goto('/#' + hash)
  await click(page, 'Cài đặt AI')
  await click(page, 'Giọng đọc và khóa Gemini, Groq')
  await page.getByLabel('Nạp tệp khóa').setInputFiles({
    name: '.env', mimeType: 'text/plain',
    buffer: Buffer.from('GEMINI_API_KEY_1=AQ.fixture\nGROQ_API_KEY_1=gsk_fixture'),
  })
  await expect(page.getByRole('dialog')).toContainText('Đã đọc tệp.')
  await page.getByLabel('Giọng đọc mặc định').selectOption('device')
  if (recording) await page.getByLabel(/Tự chuyển bản ghi/).check()
  await page.getByRole('checkbox', { name: /Tôi đã kiểm tra/ }).check()
  await click(page, 'Dùng cấu hình này')
}

async function send(page, interview = false, backup = true) {
  if (interview) {
    await page.getByLabel('Vị trí ứng tuyển').fill('QA')
    await click(page, 'Tạo câu hỏi với Gemini hoặc Groq')
  } else {
    await click(page, 'Nhập câu trả lời')
    await page.locator('.answer textarea').fill('One tea, please.')
    await click(page, backup ? 'Nhận xét với Gemini hoặc Groq' : 'Nhận xét với Gemini')
  }
  await expect.poll(() => count(page)).toBe(1)
}

for (const interview of [false, true]) {
  for (const managed of [false, true]) {
    const action = managed ? 'Tắt AI trong phiên' : 'Xóa key'
    test(action + ' prevents a late retry: ' + (interview ? 'interview' : 'feedback'), async ({ page }) => {
      await start(page, interview ? 'phong-van' : 'hoi-thoai', managed)
      await send(page, interview)
      await click(page, 'Cài đặt AI')
      await click(page, action)
      expect(await page.evaluate(() => window.aiCalls[0].signal.aborted)).toBe(true)
      await page.evaluate(() => window.aiCalls[0].fail(503))
      await page.waitForTimeout(1300)
      expect(await count(page)).toBe(1)
      await expect(page.locator('.result, .interviewGenerationError, [role=alert]')).toHaveCount(0)
      if (interview) {
        await expect(button(page, 'Cài đặt Gemini để tạo câu hỏi')).toBeEnabled()
        await expect(page.getByLabel('Vị trí ứng tuyển')).toHaveValue('QA')
      } else {
        await expect(button(page, 'Cài đặt AI để nhận xét')).toHaveCount(0)
        await expect(button(page, 'Cài đặt AI')).toBeEnabled()
        await expect(page.locator('.answer textarea')).toHaveValue('One tea, please.')
      }
    })
  }
}

test('disabling during 503 backoff stops the timer; a late JSON body is also ignored', async ({ page }) => {
  await start(page, 'hoi-thoai')
  await send(page)
  await click(page, 'Cài đặt AI')
  await page.evaluate(() => window.aiCalls[0].fail(503))
  await page.waitForTimeout(80)
  await click(page, 'Xóa key')
  await page.waitForTimeout(1300)
  expect(await count(page)).toBe(1)

  await start(page, 'phong-van', true)
  await send(page, true)
  await page.evaluate(() => window.aiCalls[0].delayBody())
  await page.waitForFunction(() => !!window.aiCalls[0].finish)
  await click(page, 'Cài đặt AI')
  await click(page, 'Tắt AI trong phiên')
  await page.evaluate(() => window.aiCalls[0].finish({
    questions: [1, 2, 3].map(n => ({ en: 'Stale ' + n, vi: 'Dịch', tip: 'Tip' })),
  }))
  await expect(page.locator('.interview h3')).not.toContainText('Stale')
  await expect(page.locator('.interviewQuestionSource')).toContainText('có sẵn')
  await expect(page.locator('[role=alert]')).toHaveCount(0)
})

test('Groq opt-out persists, and the selected-model probe respects the original 429', async ({ page }) => {
  await start(page, 'hoi-thoai')
  await click(page, 'Cài đặt AI')
  await page.getByLabel(/Dùng Groq dự phòng/).uncheck()
  await click(page, 'Lưu cài đặt')
  await send(page, false, false)
  await page.evaluate(() => window.aiCalls[0].fail(429))
  await expect(page.getByRole('alert')).toContainText('120 giây')
  await click(page, 'Cài đặt AI')
  await expect(page.getByLabel(/Dùng Groq dự phòng/)).not.toBeChecked()
  await click(page, 'Kiểm tra model')
  await click(page, 'Thử model đã chọn')
  await expect(page.getByRole('dialog').getByRole('status')).toContainText('Hãy chờ thêm')
  expect(await count(page)).toBe(1)
  await click(page, 'Lưu cài đặt')
  await click(page, 'Nhận xét với Gemini')
  await expect(page.getByRole('alert')).toContainText('Hãy chờ thêm')
  expect(await count(page)).toBe(1)
  await page.reload()
  await start(page, 'hoi-thoai')
  await click(page, 'Cài đặt AI')
  await expect(page.getByLabel(/Dùng Groq dự phòng/)).not.toBeChecked()
})

test('Gemini quota falls back to Qwen without sending a WAV or inferring pronunciation', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 812 })
  await start(page, 'luyen-noi')
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')
  await click(page, 'Nhận xét với Gemini hoặc Groq')
  await expect.poll(() => count(page)).toBe(1)
  await page.evaluate(() => window.aiCalls[0].transcript())
  await expect.poll(() => count(page)).toBe(2)
  await page.evaluate(() => window.aiCalls[1].fail(429))
  await expect.poll(() => count(page)).toBe(3)
  const send = await page.evaluate(() => window.aiCalls[2].data)
  expect(send.model).toBe('qwen/qwen3.8-27b')
  expect(send.messages[0].content).toContain('Tea please.')
  expect(JSON.stringify(send)).not.toMatch(/inlineData|audio\/wav|sharePlan|streakDays|Listen independently/)
  await page.evaluate(() => window.aiCalls[2].complete({
    usage: 'Text only', pronunciation: 'Impossible assessment', focus: 'tea',
  }))
  const result = page.locator('.result')
  await expect(result).toContainText('Text only')
  await expect(result).toContainText('Groq')
  await expect(result).not.toContainText('Impossible assessment')
  await expect(result.locator('.focusWord')).toHaveCount(0)
  expect(await page.evaluate(() => document.body.scrollWidth)).toBe(375)
})

test('explicit control help works with configured Groq; answers come directly from handbook', async ({ page }) => {
  await start(page, 'phong-van')
  await click(page, /^Trợ lý(?: ảo)? Speakly$/)
  const input = page.locator('.guideForm input')
  await input.fill('Làm sao để lưu câu trong Luyện nói?')
  await input.press('Enter')
  const answer = page.locator('.guideLine.assistant').last()
  await expect(answer).toContainText('Ôn câu đã lưu')
  await expect(answer).not.toContainText('Bài tập')
  await page.locator('.uiLanguagePicker').selectOption('en')
  await input.fill('How do I record in Speaking?')
  await input.press('Enter')
  await expect(answer).toContainText('Listen back')
  expect(await count(page)).toBe(0)
})

for (const managed of [false, true]) {
  test('recording fallback off: Gemini region 400 keeps WAV and offers explicit Groq recovery: ' + (managed ? 'relay' : 'direct'), async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 812 })
    await start(page, 'luyen-noi', managed)
    await click(page, 'Cài đặt AI')
    await page.getByLabel(/Tự chuyển bản ghi/).uncheck()
    await click(page, 'Lưu cài đặt')
    await page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')
    await click(page, 'Nhận xét với Gemini hoặc Groq')
    await expect.poll(() => count(page)).toBe(1)
    await page.evaluate(v => window.aiCalls[0].region(v), managed)
    const choice = button(page, 'Chép lời và nhận xét bằng Groq')
    await expect(choice).toBeEnabled()
    await expect(page.getByRole('alert')).toContainText('Google không hỗ trợ khu vực')
    if (managed) await expect(page.getByRole('alert')).toContainText('77343381-495d-41d4-9871-59d9453a4430')
    else await expect(page.getByRole('alert')).not.toContainText('Mã đối chiếu')
    await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
    await expect(button(page, 'Nhận xét với Gemini hoặc Groq')).toHaveCount(0)
    expect(await count(page)).toBe(1) // No Groq upload until explicitly selected.
    await choice.click()
    await expect.poll(() => count(page)).toBe(2)
    const asr = await page.evaluate(() => ({ endpoint: window.aiCalls[1].endpoint, data: window.aiCalls[1].data }))
    expect(asr.endpoint).toContain('/audio/transcriptions')
    expect(asr.data.model).toBe('whisper-large-v3-turbo')
    expect(managed ? asr.data.wav?.length : asr.data.file).toBeTruthy()
    await page.evaluate(() => window.aiCalls[1].whisper())
    await expect.poll(() => count(page)).toBe(3)
    const coach = await page.evaluate(() => ({ endpoint: window.aiCalls[2].endpoint, data: window.aiCalls[2].data }))
    expect(coach.endpoint).toContain('api.groq.com/openai/v1/chat/completions')
    expect(coach.data.messages[0].content).toContain('Tea please.')
    expect(JSON.stringify(coach)).not.toMatch(/inlineData|audio\/wav|Listen independently/)
    await page.evaluate(() => window.aiCalls[2].complete({
      usage: 'Text-only review', pronunciation: 'Do not show this', focus: 'tea',
    }))
    await expect(page.locator('.result')).toContainText('Text-only review')
    await expect(page.locator('.result')).not.toContainText('Do not show this')
    await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
    expect(await count(page)).toBe(3)
  })
}

test('explicit remembered Groq recording preference avoids calling Gemini after reload', async ({ page }) => {
  await start(page, 'luyen-noi', true)
  await click(page, 'Cài đặt AI')
  await page.getByRole('checkbox', { name: /Dùng Groq mặc định khi nhận xét bản ghi/ }).check()
  await click(page, 'Lưu cài đặt')
  await page.reload()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')
  await expect(button(page, 'Chép lời và nhận xét bằng Groq')).toBeEnabled()
  expect(await count(page)).toBe(0)
  await click(page, 'Chép lời và nhận xét bằng Groq')
  await expect.poll(() => count(page)).toBe(1)
  expect(await page.evaluate(() => window.aiCalls[0].endpoint)).toContain('api.groq.com/openai/v1/audio/transcriptions')
  await page.evaluate(() => window.aiCalls[0].whisper())
  await expect.poll(() => count(page)).toBe(2)
  expect(await page.evaluate(() => window.aiCalls[1].endpoint)).toContain('api.groq.com/openai/v1/chat/completions')
  await page.evaluate(() => window.aiCalls[1].complete({ usage: 'Groq only' }))
  await expect(page.locator('.result')).toContainText('Groq only')
  expect(await count(page)).toBe(2)
})

const reviewButton = 'Nhận xét với Gemini hoặc Groq'
const pickClip = page => page.getByLabel('Dùng tệp ghi âm').setInputFiles('public/audio/0-0.mp3')

for (const managed of [false, true]) {
  test('one review click switches from regional denial to Whisper and text feedback: ' + (managed ? 'relay' : 'direct'), async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 812 })
    await start(page, 'luyen-noi', managed, true)
    await pickClip(page)
    await expect(button(page, reviewButton)).toHaveAccessibleDescription(/Groq có thể nhận bản ghi.*5 giây/)
    expect(await count(page)).toBe(0)
    expect(await page.evaluate(() => document.body.scrollWidth)).toBe(375)
    await click(page, reviewButton)
    await expect.poll(() => count(page)).toBe(1)
    await page.evaluate(v => window.aiCalls[0].region(v), managed)
    await expect.poll(() => count(page)).toBe(2)
    const speech = await page.evaluate(() => window.aiCalls[1].data)
    expect(speech.model).toBe('whisper-large-v3-turbo')
    expect(managed ? speech.wav?.length : speech.file).toBeTruthy()
    await page.evaluate(() => window.aiCalls[1].whisper())
    await expect.poll(() => count(page)).toBe(3)
    const text = await page.evaluate(() => window.aiCalls[2].data)
    expect(text.model).toBe('qwen/qwen3.8-27b')
    expect(text.messages[0].content).toContain('Tea please.')
    expect(JSON.stringify(text)).not.toMatch(/inlineData|audio\/wav|Listen independently/)
    await page.evaluate(() => window.aiCalls[2].complete({ usage: 'Success', pronunciation: 'Forbidden' }))
    await expect(page.locator('.result')).toContainText('Success')
    await expect(page.locator('.result')).not.toContainText('Forbidden')
    await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
    expect(await count(page)).toBe(3)
  })
}

test('one click: wait five seconds after the first Groq failure, return to Gemini, then stop', async ({ page }) => {
  await start(page, 'luyen-noi', true, true)
  await pickClip(page)
  await click(page, reviewButton)
  await expect.poll(() => count(page)).toBe(1)
  await page.evaluate(() => window.aiCalls[0].region(true))
  await expect.poll(() => count(page)).toBe(2)
  const failedAt = await page.evaluate(() => {
    const at = Date.now()
    window.aiCalls[1].busy()
    return at
  })
  await expect(page.getByRole('status').filter({ hasText: '5 giây' })).toBeVisible()
  await expect.poll(() => count(page), { timeout: 9000 }).toBe(3)
  const attempts = await page.evaluate(() => window.aiCalls.map(r => [r.endpoint, r.at, r.data.wav]))
  expect(attempts[2][0]).toContain('/audio/transcriptions')
  expect(attempts[2][1] - failedAt).toBeGreaterThanOrEqual(5000)
  expect(attempts[2][2]).toEqual(attempts[1][2])
  await page.evaluate(() => window.aiCalls[2].busy())
  await expect.poll(() => count(page)).toBe(4)
  expect(await page.evaluate(() => window.aiCalls[3].endpoint)).toContain('googleapis.com/v1beta/interactions')
  await page.evaluate(() => window.aiCalls[3].region(true))
  await expect(page.getByRole('alert')).toContainText('Gemini không chép được lời (HTTP 400)')
  await expect(page.getByRole('alert')).toContainText('77343381-495d-41d4-9871-59d9453a4430')
  await expect(button(page, reviewButton)).toBeEnabled()
  await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
  expect(await count(page)).toBe(4)
})

for (const action of ['Hủy nhận xét', 'Tắt AI trong phiên', 'Xóa key', 'Lưu cài đặt', 'unmount']) {
  test(action + ' cancels a delayed recording retry', async ({ page }) => {
    await page.clock.install()
    await start(page, 'luyen-noi', action !== 'Xóa key', true)
    await pickClip(page)
    await click(page, reviewButton)
    await expect.poll(() => count(page)).toBe(1)
    await page.evaluate(() => window.aiCalls[0].region(true))
    await expect.poll(() => count(page)).toBe(2)
    await page.evaluate(() => window.aiCalls[1].busy())
    await expect(page.getByRole('status').filter({ hasText: '5 giây' })).toBeVisible()
    if (action === 'unmount') {
      await page.evaluate(() => { location.hash = '#phong-van' })
      await expect(page.locator('.interview')).toBeVisible()
    } else if (action === 'Hủy nhận xét') await click(page, action)
    else {
      await click(page, 'Cài đặt AI')
      if (action === 'Lưu cài đặt') await page.getByLabel(/Tự chuyển bản ghi/).uncheck()
      await click(page, action)
    }
    await page.clock.fastForward(130000)
    expect(await count(page)).toBe(2)
    await expect(page.locator('.result, [role=alert]')).toHaveCount(0)
    await expect(button(page, 'Hủy nhận xét')).toHaveCount(0)
    if (action === 'Lưu cài đặt') {
      await page.reload()
      await pickClip(page)
      await expect(page.getByText(/Không gửi âm thanh dự phòng/)).toBeVisible()
    }
  })
}

test('a cancelled late feedback body cannot replace the current recording or show stale feedback', async ({ page }) => {
  await start(page, 'luyen-noi', true, true)
  await pickClip(page)
  await click(page, reviewButton)
  await expect.poll(() => count(page)).toBe(1)
  await page.evaluate(() => window.aiCalls[0].transcript())
  await expect.poll(() => count(page)).toBe(2)
  await page.evaluate(() => window.aiCalls[1].delayBody())
  await page.waitForFunction(() => !!window.aiCalls[1].finish)
  await click(page, 'Hủy nhận xét')
  expect(await page.evaluate(() => window.aiCalls[1].signal.aborted)).toBe(true)
  await page.evaluate(() => window.aiCalls[1].finish({ usage: 'Stale result' }))
  await expect(button(page, reviewButton)).toBeEnabled()
  await expect(page.locator('.result, [role=alert]')).toHaveCount(0)
  await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
  expect(await count(page)).toBe(2)
})

test('legacy opt-out is respected and the new recording option is independent; English fits mobile', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 812 })
  await page.addInitScript(() => localStorage.setItem('speakly-groq-fallback-off', '1'))
  await start(page, 'luyen-noi', true)
  await pickClip(page)
  await expect(button(page, 'Nhận xét với Gemini')).toBeVisible()
  await click(page, 'Cài đặt AI')
  await expect(page.getByLabel(/Tự chuyển bản ghi/)).not.toBeChecked()
  await page.getByLabel(/Tự chuyển bản ghi/).check()
  await expect(page.getByLabel(/Dùng Groq dự phòng/)).not.toBeChecked()
  await click(page, 'Lưu cài đặt')
  await expect(button(page, reviewButton)).toBeVisible()
  await page.locator('.uiLanguagePicker').selectOption('en')
  await expect(button(page, 'Feedback with Gemini or Groq')).toHaveAccessibleDescription(/Groq may receive the recording.*5 seconds/)
  expect(await page.evaluate(() => document.body.scrollWidth)).toBe(375)
  await click(page, 'AI settings')
  await expect(page.getByLabel(/Automatically use Groq for recordings/)).toBeChecked()
  expect(await page.locator('dialog').evaluate(el => el.scrollWidth <= el.clientWidth)).toBeTruthy()
  expect(await count(page)).toBe(0)
})

const recordingKey = 'speakly-groq-recording-fallback'
const optIn = 'Bật dự phòng bản ghi trong Cài đặt AI'
async function pendingRetry(page) {
  await page.clock.install()
  await start(page, 'luyen-noi', true, true)
  await pickClip(page)
  await click(page, reviewButton)
  await expect.poll(() => count(page)).toBe(1)
  await page.evaluate(() => window.aiCalls[0].region(true))
  await expect.poll(() => count(page)).toBe(2)
  await page.evaluate(() => window.aiCalls[1].busy())
  await expect(page.getByRole('status').filter({ hasText: '5 giây' })).toBeVisible()
}

test('new browser starts off; opt-in from the recording link persists across reload', async ({ page }) => {
  await start(page, 'luyen-noi', true)
  await pickClip(page)
  await click(page, optIn)
  const box = page.getByLabel(/Tự chuyển bản ghi/)
  await expect(box).not.toBeChecked()
  await box.check()
  await click(page, 'Lưu cài đặt')
  await page.reload()
  await pickClip(page)
  await expect(button(page, reviewButton)).toHaveAccessibleDescription(/Groq có thể nhận bản ghi/)
  expect(await count(page)).toBe(0)
})

test('a different tab can cancel a pending upload by switching recording fallback off', async ({ page, context }) => {
  await pendingRetry(page)
  const other = await context.newPage()
  await start(other, 'luyen-noi', true)
  await click(other, 'Cài đặt AI')
  await expect(other.getByLabel(/Tự chuyển bản ghi/)).toBeChecked()
  await other.getByLabel(/Tự chuyển bản ghi/).uncheck()
  await click(other, 'Lưu cài đặt')
  await expect(button(page, optIn)).toBeVisible()
  expect(await page.evaluate(k => localStorage.getItem(k), recordingKey)).toBeNull()
  await page.clock.fastForward(130000)
  expect(await count(page)).toBe(2)
  await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
})

test('the send guard rechecks storage even without a storage event in this tab', async ({ page }) => {
  await pendingRetry(page)
  await page.evaluate(k => localStorage.removeItem(k), recordingKey)
  await page.clock.fastForward(130000)
  await expect(page.getByRole('alert')).toContainText('Đã dừng vì dự phòng bản ghi')
  expect(await count(page)).toBe(2)
})

for (const enable of [true, false]) {
  test('storage quota cannot enable fallback after reload: ' + (enable ? 'enable fails' : 'disable still works'), async ({ page }) => {
    await start(page, 'luyen-noi', true, !enable)
    await page.evaluate(k => {
      const set = Storage.prototype.setItem
      Storage.prototype.setItem = function (key, value) {
        if (key === k) throw new DOMException('full', 'QuotaExceededError')
        return set.call(this, key, value)
      }
    }, recordingKey)
    await click(page, 'Cài đặt AI')
    await page.getByLabel(/Tự chuyển bản ghi/).setChecked(enable)
    await click(page, 'Lưu cài đặt')
    if (enable) await expect(page.getByRole('alert')).toContainText('Không lưu được lựa chọn')
    await page.reload()
    await pickClip(page)
    await expect(button(page, optIn)).toBeVisible()
    await click(page, reviewButton)
    await expect.poll(() => count(page)).toBe(1)
    await page.evaluate(() => window.aiCalls[0].region(true))
    await expect(button(page, 'Chép lời và nhận xét bằng Groq')).toBeVisible()
    expect(await count(page)).toBe(1)
  })
}

test('standalone Gemini ASR 503 still offers manual Groq transcription, not feedback', async ({ page }) => {
  await start(page, 'luyen-noi', true, true)
  await pickClip(page)
  await click(page, 'Kiểm tra từ đã đọc')
  await expect.poll(() => count(page)).toBe(1)
  await page.evaluate(() => window.aiCalls[0].busy())
  await expect(button(page, 'Chép bằng Groq')).toBeEnabled()
  expect(await count(page)).toBe(1)
  await click(page, 'Chép bằng Groq')
  await expect.poll(() => count(page)).toBe(2)
  await page.evaluate(() => window.aiCalls[1].whisper())
  await expect(page.locator('.readingDiff')).toContainText('Tea please.')
  expect(await count(page)).toBe(2)
  await expect(page.locator('.result')).toHaveCount(0)
})

for (const managed of [false, true]) {
  test('a malformed Whisper word never reaches React or Qwen: ' + (managed ? 'relay' : 'direct'), async ({ page }) => {
    const exceptions = []
    page.on('pageerror', error => exceptions.push(error.message))
    await start(page, 'luyen-noi', managed, true)
    await pickClip(page)
    await click(page, reviewButton)
    await expect.poll(() => count(page)).toBe(1)
    await page.evaluate(v => window.aiCalls[0].region(v), managed)
    await expect.poll(() => count(page)).toBe(2)
    await page.evaluate(() => window.aiCalls[1].invalidWord())
    await expect(page.getByRole('alert')).toContainText('Groq không chép được lời')
    await expect(page.getByRole('link', { name: 'Tải bản ghi WAV' })).toBeVisible()
    await expect(page.locator('.readingDiff, .result')).toHaveCount(0)
    expect(await count(page)).toBe(2)
    expect(exceptions).toEqual([])
  })
}
