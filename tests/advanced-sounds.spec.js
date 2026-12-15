import { expect, test } from '@playwright/test'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const drill = page => page.locator('.advSounds')
async function open(page, kind = 'sound-transfer', lang = 'vi') {
  await page.goto('/#nang-cao')
  if (lang === 'en') await page.getByLabel('Ngôn ngữ giao diện').selectOption('en')
  await page.locator('[data-advanced-drill="' + kind + '"]').press('Enter')
  await expect(drill(page)).toBeVisible()
  return drill(page)
}
async function voice(page, mode = 'ready') {
  await page.addInitScript(mode => {
    window.samples = []
    window.SpeechSynthesisUtterance = class { constructor(text) { this.text = text } }
    let counter = 0
    speechSynthesis.getVoices = () => [
      { lang: 'en-US', localService: false },
      { lang: 'en-US', localService: mode !== 'missing', id: ++counter },
    ]
    speechSynthesis.speak = item => {
      window.samples.push({ text: item.text, voice: item.voice?.id, rate: item.rate })
      window.done = () => item.onend()
      if (mode !== 'manual') queueMicrotask(window.done)
    }
  }, mode)
}
async function hide(page) {
  await page.evaluate(() => {
    Object.defineProperty(document, 'hidden', { configurable: true, value: true })
    document.dispatchEvent(new Event('visibilitychange'))
    delete document.hidden
  })
}

test('blind quiz keeps one target and voice; unseen words count once as listening, not speaking', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 })
  await voice(page)
  const panel = await open(page)
  await expect(button(panel, 'ship')).toBeDisabled()
  await button(panel, 'Nghe từ').press('Enter')
  await button(panel, 'Nghe lại từ').click()
  const [first, replay] = await page.evaluate(() => window.samples)
  expect(first).toEqual(replay)
  expect(first.voice).toBeTruthy()
  expect(['ship', 'sheep']).toContain(first.text)
  await button(panel, first.text === 'ship' ? 'sheep' : 'ship').click()
  await expect(panel).toContainText('Chưa đúng.')
  await expect(panel).toContainText('Nghe đúng: 0/1')
  await expect(panel).toContainText('không chấm phát âm')
  await panel.locator('.asAnswers button').first().click()
  await panel.locator('.asAnswers button').last().click()
  const comparison = await page.evaluate(() => window.samples.slice(-2))
  expect(comparison.map(a => a.voice)).toEqual([first.voice, first.voice])
  expect(comparison.map(a => a.text)).toEqual(['ship', 'sheep'])
  await button(panel, 'Thử cặp từ mới').click()
  await expect(button(panel, 'seat')).toBeDisabled()
  await button(panel, 'Nghe từ').click()
  const second = await page.evaluate(() => window.samples.at(-1).text)
  expect(['sit', 'seat']).toContain(second)
  await button(panel, second).click()
  await expect(panel).toContainText('Nghe đúng: 1/2')
  await button(panel, 'Thử cặp từ mới').click()
  await expect(button(panel, 'feet')).toBeDisabled()
  await button(panel, 'Nghe từ').click()
  await button(panel, 'fit').click()
  await button(panel, 'Luyện lại').click()
  await expect(button(panel, 'ship')).toBeDisabled()
  await expect(panel).not.toContainText('Nghe đúng:')
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1)).toBe(true)
})

test('US voice absence offers a fully recorded pair; private comparison and cleanup work in the real player', async ({ page }) => {
  await voice(page, 'missing')
  const uploads = []
  page.on('request', r => { if (r.method() === 'POST') uploads.push(r.url()) })
  await page.addInitScript(() => {
    const play = HTMLMediaElement.prototype.play
    const release = URL.revokeObjectURL
    window.plays = []
    window.releases = []
    HTMLMediaElement.prototype.play = function () { window.plays.push(this.src); return play.call(this) }
    URL.revokeObjectURL = url => { window.releases.push(url); release(url) }
  })
  const panel = await open(page)
  await button(panel, 'Nghe từ').click()
  await expect(button(panel, 'ship')).toBeDisabled()
  await panel.getByRole('button', { name: /Dùng bản thu/ }).click()
  const sample = page.waitForRequest(/\/audio\/words\/(make|take)\.mp3/)
  await button(panel, 'Nghe từ').click()
  const path = (await sample).url()
  await button(panel, path.endsWith('make.mp3') ? 'make' : 'take').click()
  await expect(panel).toContainText('Nghe đúng: 1/1')
  await button(panel, 'Ghi âm').click()
  await expect(button(panel, 'Dừng ghi')).toBeVisible()
  await expect(button(panel, 'Thử cặp từ mới')).toBeDisabled()
  await page.waitForTimeout(930)
  await button(panel, 'Dừng ghi').click()
  await button(panel, 'Nghe mẫu rồi nghe mình').click()
  await expect.poll(() => page.evaluate(() => window.plays.length)).toBe(3)
  const [,model,mine] = await page.evaluate(() => window.plays)
  expect(model).toBe(path)
  expect(mine).toMatch(/^blob:/)
  await button(panel, 'Thử cặp từ mới').click()
  await expect.poll(() => page.evaluate(() => window.releases)).toContain(mine)
  await button(panel, 'Nghe từ').click()
  await expect(button(panel, 'touch')).toBeEnabled()
  await button(panel, 'much').click()
  await expect(panel).toContainText('Bản thu có sẵn')
  expect(await page.evaluate(() => window.samples.length)).toBe(0)
  expect(await page.evaluate(() => JSON.stringify(localStorage))).not.toContain('blob:')
  expect(uploads).toEqual([])
})

test('stop, changing lessons and hiding the tab all invalidate late quiz completion', async ({ page }) => {
  await voice(page, 'manual')
  const panel = await open(page)
  await button(panel, 'Nghe từ').click()
  await button(panel, 'Dừng phát').click()
  await page.evaluate(() => window.done())
  await expect(button(panel, 'ship')).toBeDisabled()
  await button(panel, 'Nghe từ').click()
  await panel.getByRole('combobox').selectOption('θ-s')
  await page.evaluate(() => window.done())
  await expect(button(panel, 'thin')).toBeDisabled()
  await button(panel, 'Nghe từ').click()
  await hide(page)
  await page.evaluate(() => window.done())
  await expect(button(panel, 'sin')).toBeDisabled()
})

test('echo chunks, shadow a single uninterrupted model at 1x, then transfer to a sentence without a model', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 740 })
  await voice(page)
  const panel = await open(page, 'echo-shadow', 'en')
  await panel.getByRole('combobox', { name: 'Situation' }).selectOption('deadline')
  await expect(panel.locator('mark')).toHaveText('draft')
  await button(panel, 'Play chunk').click()
  await button(panel, 'Next chunk').click()
  await expect(panel.locator('mark')).toHaveText('Friday')
  await button(panel, 'Play chunk').click()
  await button(panel, 'Try shadowing').click()
  await button(panel, 'Play continuously').click()
  const samples = await page.evaluate(() => window.samples)
  expect(samples.map(item => item.text)).toEqual(['Could you send me the draft', 'by Friday afternoon?', 'Could you send me the draft by Friday afternoon?'])
  expect(samples.map(item => item.rate)).toEqual([1, 1, 1])
  await button(panel, 'Record while shadowing').click()
  await expect(button(panel, 'Stop recording')).toBeVisible()
  expect((await page.evaluate(() => window.samples.at(-1))).text).toBe(samples[2].text)
  await button(panel, 'Cancel recording').click()
  await button(panel, 'Try a new sentence').click()
  await expect(panel.locator('mark')).toHaveText('Monday')
  await expect(button(panel, 'Play continuously')).toHaveCount(0)
  await expect(button(panel, 'Record')).toBeEnabled()
  await panel.getByRole('checkbox').check()
  expect(await page.evaluate(() => window.samples.length)).toBe(4)
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1)).toBe(true)
})

test('echo works without local TTS using a packaged sample, and respects denied, hidden and late mic requests', async ({ page }) => {
  await voice(page, 'missing')
  await page.addInitScript(() => {
    window.stops = 0
    navigator.mediaDevices.getUserMedia = async () => {
      if (!window.pending) throw new DOMException('', 'NotAllowedError')
      return new Promise(resolve => {
        window.approve = () => resolve({ getTracks: () => [{ stop() { window.stops++ } }] })
      })
    }
  })
  const panel = await open(page, 'echo-shadow')
  await button(panel, 'Nghe cụm').click()
  await panel.getByRole('button', { name: /Dùng bản thu/ }).click()
  await button(panel, 'Nghe cụm').click()
  await expect(button(panel, 'Ghi âm')).toBeVisible({ timeout: 8000 })
  await button(panel, 'Ghi âm').click()
  await expect(panel.getByRole('alert')).toContainText('Chưa có quyền dùng micrô.')
  await page.evaluate(() => { window.pending = true })
  await button(panel, 'Ghi âm').click()
  await expect(button(panel, 'Hủy ghi âm')).toBeVisible()
  await hide(page)
  await page.evaluate(() => window.approve())
  await expect(panel.getByRole('alert')).toContainText('Đã dừng micrô')
  await expect.poll(() => page.evaluate(() => window.stops)).toBe(1)
  await button(panel, 'Ghi âm').click()
  await expect(button(panel, 'Hủy ghi âm')).toBeVisible()
  await page.locator('.advancedBack').click()
  await page.evaluate(() => window.approve())
  await expect.poll(() => page.evaluate(() => window.stops)).toBe(2)
  await expect(page.locator('[data-advanced-drill="echo-shadow"]')).toBeFocused()
})

test('active mic releases on lesson change or tab hide, with no partial take or broken header state', async ({ page }) => {
  await voice(page)
  await page.addInitScript(() => {
    const start = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
    navigator.mediaDevices.getUserMedia = async opts => {
      const stream = await start(opts)
      window.track = stream.getAudioTracks()[0]
      return stream
    }
  })
  const panel = await open(page, 'echo-shadow')
  for (const action of ['hide', 'change', 'leave']) {
    await button(panel, 'Nghe cụm').click()
    await button(panel, 'Ghi âm').click()
    await expect(button(panel, 'Dừng ghi')).toBeVisible()
    await expect(page.locator('.advancedPractice')).toHaveAttribute('data-mic', 'true')
    if (action === 'hide') await hide(page)
    if (action === 'change') await panel.getByRole('combobox').selectOption('booking')
    if (action === 'leave') await page.locator('.advancedBack').click()
    await expect.poll(() => page.evaluate(() => window.track.readyState)).toBe('ended')
    await expect(page.locator('.advancedPractice')).not.toHaveAttribute('data-mic')
    await expect(button(panel, 'Nghe bản thu')).toHaveCount(0)
    if (action === 'hide') await button(panel, 'Cụm tiếp theo').click()
  }
})

test('a stalled voice is recoverable and does not give credit for guessing', async ({ page }) => {
  await page.clock.install()
  await voice(page, 'manual')
  const panel = await open(page)
  await button(panel, 'Nghe từ').click()
  await expect(button(panel, 'Dừng phát')).toBeVisible()
  await page.clock.fastForward(23000)
  await expect(panel.getByRole('alert')).toContainText('Phát âm thanh mất quá lâu')
  await page.evaluate(() => window.done())
  await expect(button(panel, 'ship')).toBeDisabled()
  await expect(panel).not.toContainText('Nghe đúng:')
})
