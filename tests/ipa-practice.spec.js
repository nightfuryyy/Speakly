import { expect, test } from '@playwright/test'
import { contrasts } from '../src/ipaPractice.js'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const label = 'Luyện phát âm IPA'
async function openPractice(page) {
  await page.goto('/')
  await button(page, label).click()
  const modal = page.getByRole('dialog', { name: label })
  await expect(modal).toBeVisible()
  return modal
}

async function voice(page, manual = false) {
  await page.addInitScript(manual => {
    window.calls = []
    window.SpeechSynthesisUtterance = class {
      constructor(text) { this.text = text }
    }
    const local = { localService: true, lang: 'en-US' }
    speechSynthesis.getVoices = () => [{ localService: false, lang: 'en-US' }, local]
    speechSynthesis.speak = utterance => {
      window.calls.push({ text: utterance.text, local: utterance.voice === local, lang: utterance.lang })
      window.finishVoice = () => utterance.onend()
      if (!manual) queueMicrotask(window.finishVoice)
    }
  }, manual)
}

test('IPA opens from Speaking without moving Studio, sample, or lesson; accessible at 320, 375 and desktop', async ({ page }) => {
  for (const width of [320, 375, 1440]) {
    await page.setViewportSize({ width, height: width === 1440 ? 900 : 667 })
    await page.goto('/')
    await page.evaluate(() => document.fonts.ready)
    const entry = button(page, label)
    await expect(entry).toBeInViewport({ ratio: 1 })
    await expect(page.locator('.speakingActions button').first()).toHaveAccessibleName('Tạo bài luyện với AI')
    if (width >= 375) await expect(button(page, 'Nghe mẫu')).toBeInViewport({ ratio: 1 })
    await button(page, 'Câu tiếp').click()
    const lesson = await page.getByRole('main').getByRole('heading', { level: 3 }).getAttribute('aria-label')
    expect(lesson).toBeTruthy()
    await entry.press('Enter')
    const modal = page.getByRole('dialog', { name: label })
    await expect(modal).toContainText('General American')
    await expect(modal.getByRole('option')).toHaveCount(contrasts.length)
    await expect(modal).toContainText('/ʃɪp/')
    await expect(modal).toContainText('/ʃip/')
    expect(await modal.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true)
    await page.keyboard.press('r')
    await page.keyboard.press('ArrowRight')
    await page.keyboard.press('Escape')
    await expect(entry).toBeFocused()
    await expect(page.getByRole('main').getByRole('heading', { level: 3 })).toHaveAccessibleName(lesson)
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  }
})

test('quiz replays one English word, scores listening once and hands the correct target to speaking', async ({ page }) => {
  await voice(page)
  const modal = await openPractice(page)
  await expect(button(modal, 'ship')).toBeDisabled()
  await button(modal, 'Nghe từ bí mật').click()
  await button(modal, 'Nghe lại từ').click()
  const [a, b] = await page.evaluate(() => window.calls)
  expect(['ship', 'sheep']).toContain(a.text)
  expect(a).toEqual({ text: a.text, local: true, lang: 'en-US' })
  expect(a).toEqual(b)
  await button(modal, a.text === 'ship' ? 'sheep' : 'ship').click()
  await expect(modal).toContainText('Chưa đúng.')
  await expect(modal).toContainText('Nghe đúng: 0/1')
  const repeat = button(modal, 'Nói theo: ' + a.text)
  await expect(repeat).toBeFocused()
  await repeat.press('Enter')
  await expect(button(modal, 'Ghi âm')).toBeFocused()
  await expect(modal).toContainText('không chấm phát âm')
  await expect(modal.getByRole('status')).toContainText(a.text)
  await button(modal, 'Nghe phân biệt').click()
  await expect(button(modal, 'ship')).toHaveCount(0)
  await button(modal, 'Cặp từ tiếp').click()
  await expect(button(modal, 'seat')).toBeDisabled()
  await button(modal, 'Nghe từ bí mật').click()
  const answer = await page.evaluate(() => window.calls.at(-1).text)
  await button(modal, answer).click()
  await expect(modal).toContainText('Đúng rồi!')
  await expect(modal).toContainText('Nghe đúng: 1/2')
  await button(modal, 'Cặp từ tiếp').click()
  await expect(button(modal, 'feet')).toBeDisabled()
  await button(modal, 'Luyện lại').click()
  await expect(button(modal, 'sheep')).toBeDisabled()
  await expect(modal).not.toContainText('Nghe đúng:')
})

test('changing the sound or stopping play invalidates a late speech event; English covers every contrast', async ({ page }) => {
  await voice(page, true)
  await page.setViewportSize({ width: 320, height: 630 })
  await page.goto('/')
  await page.locator('.uiLanguagePicker').selectOption('en')
  await button(page, 'IPA pronunciation practice').click()
  const modal = page.getByRole('dialog')
  await button(modal, 'Play hidden word').click()
  await button(modal, 'Stop playback').click()
  await page.evaluate(() => window.finishVoice())
  await expect(button(modal, 'ship')).toBeDisabled()
  await button(modal, 'Play hidden word').click()
  const selector = modal.getByRole('combobox', { name: 'Choose a contrast' })
  await selector.selectOption('θ-s')
  await page.evaluate(() => window.finishVoice())
  await expect(button(modal, 'thin')).toBeDisabled()
  await expect(modal).toContainText('Voiceless')
  await expect(modal).toContainText('between your teeth')
  for (const contrast of contrasts) {
    await selector.selectOption(contrast.id)
    await expect(modal).toContainText(contrast.rounds[0].words[0])
    expect(await modal.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true)
  }
  await button(modal, 'Repeat').click()
  await expect(modal).toContainText('Self-comparison only')
})

test('no local US voice cannot unlock the quiz; switch to real packaged audio instead', async ({ page }) => {
  await page.addInitScript(() => { speechSynthesis.getVoices = () => [] })
  const modal = await openPractice(page)
  await button(modal, 'Nghe từ bí mật').click()
  await expect(modal.getByRole('alert')).toContainText('Cài giọng Anh Mỹ')
  await expect(button(modal, 'sheep')).toBeDisabled()
  await button(modal, 'Dùng bản thu: two / do').click()
  const sample = page.waitForRequest(/\/audio\/words\/(two|do)\.mp3/)
  await button(modal, 'Nghe từ bí mật').click()
  const answer = (await sample).url().endsWith('/two.mp3') ? 'two' : 'do'
  await button(modal, answer).click()
  await expect(modal).toContainText('Nghe đúng: 1/1')
})

test('fake microphone records locally, comparison plays a real sample then the take; old audio is released', async ({ page }) => {
  const uploads = []
  page.on('request', r => { if (r.method() === 'POST') uploads.push(r.url()) })
  await page.addInitScript(() => {
    const play = HTMLMediaElement.prototype.play
    const release = URL.revokeObjectURL
    window.audio = []
    window.revoked = []
    HTMLMediaElement.prototype.play = function () { window.audio.push(this.src); return play.call(this) }
    URL.revokeObjectURL = url => { window.revoked.push(url); release(url) }
  })
  const modal = await openPractice(page)
  await modal.getByRole('combobox').selectOption('t-d')
  await button(modal, 'Nói theo').click()
  await button(modal, 'Ghi âm').click()
  await expect(button(modal, 'Dừng ghi')).toBeVisible()
  await expect(modal.getByRole('combobox')).toBeDisabled()
  await expect(button(modal, 'Cặp từ tiếp')).toBeDisabled()
  await expect(button(modal, 'Nghe do /d/')).toBeDisabled()
  await page.waitForTimeout(950) // Accumulate samples from the browser's fake microphone.
  await button(modal, 'Dừng ghi').click()
  await button(modal, 'Nghe mẫu rồi nghe lại').click()
  await expect.poll(() => page.evaluate(() => window.audio.length)).toBe(2)
  const [first, second] = await page.evaluate(() => window.audio)
  expect(first).toMatch(/\/audio\/words\/two\.mp3$/)
  expect(second).toMatch(/^blob:/)
  await button(modal, 'Nghe do /d/').click()
  await expect(button(modal, 'Nghe bản thu')).toHaveCount(0)
  await button(modal, 'Cặp từ tiếp').click()
  await expect.poll(() => page.evaluate(() => window.revoked)).toContain(second)
  await page.keyboard.press('Escape')
  await expect(button(page, label)).toBeFocused()
  expect(uploads).toEqual([])
  expect(await page.evaluate(() => JSON.stringify(localStorage))).not.toContain('blob:')
})

test('revoked or pending microphone access is recoverable, hidden tab and Escape release late streams', async ({ page }) => {
  await page.addInitScript(() => {
    window.stops = 0
    navigator.mediaDevices.getUserMedia = async () => {
      if (window.deny) throw new DOMException('', 'NotAllowedError')
      return new Promise(resolve => {
        window.approve = () => resolve({ getTracks: () => [{ stop() { window.stops++ } }] })
      })
    }
  })
  const modal = await openPractice(page)
  await button(modal, 'Nói theo').click()
  await page.evaluate(() => { window.deny = true })
  await button(modal, 'Ghi âm').click()
  await expect(modal.getByRole('alert')).toContainText('Chưa có quyền dùng micrô')
  await page.evaluate(() => { window.deny = false })
  await button(modal, 'Ghi âm').click()
  await expect(button(modal, 'Hủy ghi âm')).toBeVisible()
  await page.evaluate(() => {
    Object.defineProperty(document, 'hidden', { configurable: true, value: true })
    document.dispatchEvent(new Event('visibilitychange'))
    delete document.hidden
    window.approve()
  })
  await expect(modal.getByRole('alert')).toContainText('Đã dừng micrô')
  await expect.poll(() => page.evaluate(() => window.stops)).toBe(1)
  await button(modal, 'Ghi âm').click()
  await expect(button(modal, 'Hủy ghi âm')).toBeVisible()
  await page.keyboard.press('Escape')
  await page.evaluate(() => window.approve())
  await expect.poll(() => page.evaluate(() => window.stops)).toBe(2)
  await expect(button(page, label)).toBeFocused()
  await button(page, 'Ghi âm').click()
  await expect(button(page, label)).toBeDisabled()
  await button(page, 'Hủy yêu cầu micrô').click()
  await expect(button(page, label)).toBeEnabled()
})

test('a stalled voice times out without guessing or accepting an answer', async ({ page }) => {
  await page.clock.install()
  await voice(page, true)
  const modal = await openPractice(page)
  await button(modal, 'Nghe từ bí mật').click()
  await expect(button(modal, 'Dừng phát')).toBeVisible()
  await page.clock.fastForward(13000)
  await expect(modal.getByRole('alert')).toContainText('Cài giọng Anh Mỹ')
  await page.evaluate(() => window.finishVoice())
  await expect(button(modal, 'ship')).toBeDisabled()
  await expect(modal).not.toContainText('Nghe đúng:')
})

test('a hidden tab stops an active microphone, does not keep a partial recording, and permits a retry', async ({ page }) => {
  await page.addInitScript(() => {
    const start = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
    navigator.mediaDevices.getUserMedia = async opts => {
      const stream = await start(opts)
      window.testTrack = stream.getAudioTracks()[0]
      return stream
    }
  })
  const modal = await openPractice(page)
  await button(modal, 'Nói theo').click()
  await button(modal, 'Ghi âm').click()
  await expect(button(modal, 'Dừng ghi')).toBeVisible()
  await page.evaluate(() => {
    Object.defineProperty(document, 'hidden', { configurable: true, value: true })
    document.dispatchEvent(new Event('visibilitychange'))
    delete document.hidden
  })
  await expect(modal.getByRole('alert')).toContainText('Đã dừng micrô')
  await expect.poll(() => page.evaluate(() => window.testTrack.readyState)).toBe('ended')
  await expect(button(modal, 'Nghe bản thu')).toHaveCount(0)
  await button(modal, 'Ghi âm').click()
  await expect(button(modal, 'Dừng ghi')).toBeVisible()
  await button(modal, 'Hủy ghi âm').click()
  await expect(button(modal, 'Ghi âm')).toBeEnabled()
  await expect.poll(() => page.evaluate(() => window.testTrack.readyState)).toBe('ended')
})

test('teacher explains each side without speaking; practice only uses the chosen English line', async ({ page }) => {
  await voice(page)
  await page.setViewportSize({ width: 320, height: 640 })
  const modal = await openPractice(page)
  const picker = modal.getByRole('combobox')
  await expect(modal).toContainText('Bắt đầu từ âm tiếng Việt')
  for (const id of ['ɪ-i', 'θ-s', 'ð-d', 'l-ɹ', 'n-ŋ']) {
    const contrast = contrasts.find(c => c.id === id)
    await picker.selectOption(id)
    for (const [i, symbol] of contrast.phones.entries()) {
      if (i) await button(modal, 'Xem cách đọc âm /' + symbol + '/').click()
      await expect(modal).toContainText('Luồng hơi')
      await expect(modal).toContainText('Lưỡi')
      await expect(modal).toContainText('Môi và hàm')
      expect(await modal.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true)
    }
  }
  await picker.selectOption('θ-s')
  await button(modal, 'Tiếp: Tự sửa').press('Enter')
  await expect(modal).toContainText('Lỗi hay gặp')
  await expect(modal).toContainText('Tự kiểm tra')
  await button(modal, 'Tiếp: Ghép câu').press('Enter')
  const { default: guides } = await import('../src/ipaTeacherData.js')
  const { sentence, phrase } = guides['θ']
  await expect(modal).toContainText(sentence)
  expect(await page.evaluate(() => window.calls)).toEqual([])
  for (const text of [phrase, sentence]) {
    await button(modal, 'Nghe chậm: ' + text).click()
    await expect(button(modal, 'thin')).toBeDisabled()
  }
  expect(await page.evaluate(() => window.calls)).toEqual(
    [phrase, sentence].map(text => ({ text, local: true, lang: 'en-US' })))
  await button(modal, 'Tập nói: ' + sentence).click()
  await expect(modal.getByRole('status')).toContainText(sentence)
  await expect(button(modal, 'Ghi âm')).toBeFocused()
  await expect(button(modal, 'Dừng ghi')).toHaveCount(0)
  await expect(modal).toContainText('Tối đa 12 giây')
  await button(modal, 'Xem cách đọc âm /s/').click()
  await expect(modal.getByRole('status')).toContainText('sin')
  await expect(modal.getByRole('status')).not.toContainText(sentence)
})

test('a recorded word pair never authorizes remote speech for an unrecorded sentence', async ({ page }) => {
  await page.addInitScript(() => {
    window.speakCount = 0
    speechSynthesis.getVoices = () => [{ localService: false, lang: 'en-US' }]
    speechSynthesis.speak = () => { window.speakCount++ }
  })
  const modal = await openPractice(page)
  await modal.getByRole('combobox').selectOption('t-d')
  await button(modal, 'Ghép câu').click()
  const { default: guides } = await import('../src/ipaTeacherData.js')
  await button(modal, 'Nghe chậm: ' + guides.t.sentence).click()
  await expect(modal.getByRole('alert')).toContainText('giọng Anh Mỹ')
  await expect(button(modal, 'two')).toBeDisabled()
  expect(await page.evaluate(() => window.speakCount)).toBe(0)
})
