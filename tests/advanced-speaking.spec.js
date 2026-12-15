import { expect, test } from '@playwright/test'
import { gapScenes, storyPairs } from '../src/advanced-speaking-data.js'

const button = (section, name) => section.getByRole('button', { name, exact: true })

async function open(page, kind) {
  await page.goto('/#nang-cao')
  await page.locator('[data-advanced-drill="' + kind + '"]').press('Enter')
  const drill = page.locator('.advSpeaking')
  await expect(drill).toBeVisible()
  return drill
}

test('4/3/2 keeps the same three notes, times out each round and transfers to an unlisted topic', async ({ page }) => {
  await page.clock.install()
  await page.setViewportSize({ width: 320, height: 680 })
  const drill = await open(page, 'retell-432')
  const [story, unseen] = storyPairs[0]
  await expect(drill.getByRole('textbox')).toHaveCount(3)
  await drill.getByRole('textbox').first().fill('hotel closed')
  for (const [i, seconds] of [240, 180, 120].entries()) {
    await expect(drill.getByRole('timer')).toHaveText((4 - i) + ':00')
    await expect(drill).toContainText(story.prompt)
    await expect(drill).not.toContainText(unseen.prompt)
    await button(drill, 'Chỉ bấm giờ').click()
    await expect(drill).toContainText('hotel closed')
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1)).toBe(true)
    await page.clock.fastForward(seconds * 1000 + 250)
    await expect(drill.getByRole('checkbox')).toHaveCount(3)
    await expect(drill.getByRole('checkbox').first()).not.toBeChecked()
    await drill.getByRole('checkbox').first().check()
    await button(drill, i === 2 ? 'Thử chủ đề mới' : 'Kể lại trong ' + (3 - i) + ':00').click()
  }
  await expect(drill).toContainText(unseen.prompt)
  await expect(drill).not.toContainText('hotel closed')
  await button(drill, 'Chỉ bấm giờ').click()
  await page.clock.fastForward(120250)
  await expect(drill.getByRole('status')).toContainText('Đã thử đề mới')
  await button(drill, 'Xóa các lượt và chọn đề khác').click()
  await expect(drill.getByRole('textbox').first()).toHaveValue('')
  await expect(drill).not.toContainText(unseen.prompt)
})

test('equal 30-second practice, interruption and a no-mic path work in English', async ({ page }) => {
  await page.clock.install()
  await page.addInitScript(() => {
    navigator.mediaDevices.getUserMedia = async () => { throw new DOMException('', 'NotAllowedError') }
  })
  const drill = await open(page, 'retell-432')
  await page.getByLabel('Ngôn ngữ giao diện').selectOption('en')
  await drill.getByLabel('Pace').selectOption('gentle')
  await button(drill, 'Record').click()
  await expect(drill.getByRole('alert')).toContainText('Microphone unavailable')
  await button(drill, 'Timer only').click()
  await page.clock.fastForward(2500)
  await expect(drill.getByRole('timer')).toHaveText('0:28')
  await page.evaluate(() => window.dispatchEvent(new Event('pagehide')))
  await page.clock.fastForward(30000)
  await expect(drill.getByRole('checkbox')).toHaveCount(0)
  for (const next of ['Retell in 0:30', 'Try a new topic']) {
    await expect(drill.getByRole('timer')).toHaveText('0:30')
    await button(drill, 'Timer only').click()
    await page.clock.fastForward(30500)
    await button(drill, next).click()
  }
  await expect(drill).toContainText(storyPairs[0][1].prompt)
  await expect(drill.getByRole('timer')).toHaveText('0:30')
})

test('hidden constraints need the right question, proposal and confirmation before the second role', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 })
  await page.addInitScript(() => { speechSynthesis.getVoices = () => [{ localService: false, lang: 'en-US' }] })
  const drill = await open(page, 'information-gap')
  await button(drill, 'Nghe người đối thoại').click()
  await expect(drill.getByRole('alert')).toContainText('Không có giọng tiếng Anh')
  for (const round of gapScenes[0].rounds) {
    const secret = round.ask.find(o => o.advances).reply
    await expect(drill).not.toContainText(secret)
    for (const stage of [round.ask, round.plan, round.confirm]) {
      await button(drill, 'Mở các câu để chọn').press('Enter')
      const miss = stage.find(o => !o.advances)
      await button(drill, miss.line).click()
      await expect(drill).toContainText(miss.reply)
      await expect(drill).not.toContainText('Hai bên đã thống nhất.')
      if (stage === round.ask) await expect(drill).not.toContainText(secret)
      await button(drill, stage.find(o => o.advances).line).click()
      await expect(drill).toContainText(secret)
      expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1)).toBe(true)
    }
    await expect(drill).toContainText('Hai bên đã thống nhất.')
    if (round === gapScenes[0].rounds[0]) await button(drill, 'Đổi vai với điều kiện mới').click()
  }
  await button(drill, 'Xóa các lượt và chọn tình huống khác').click()
  await expect(drill).toContainText(gapScenes[1].rounds[0].brief[0])
})

test('a local take replays without uploads and is revoked on exit; pending permission is safely cancelled', async ({ page }) => {
  const uploads = []
  page.on('request', r => { if (r.method() === 'POST' && !r.url().endsWith('/__speakly/error')) uploads.push(r.url()) })
  await page.addInitScript(() => {
    window.revoked = []
    const release = URL.revokeObjectURL
    URL.revokeObjectURL = url => { window.revoked.push(url); release(url) }
    const play = HTMLMediaElement.prototype.play
    HTMLMediaElement.prototype.play = function () { window.played = this.src; return play.call(this) }
  })
  const drill = await open(page, 'retell-432')
  await button(drill, 'Ghi âm').click()
  await expect(button(drill, 'Dừng ghi')).toBeVisible()
  await page.waitForTimeout(1100) // Chrome's synthetic device needs time to emit samples.
  await button(drill, 'Dừng ghi').click()
  await button(drill, 'Nghe lượt 1').click()
  const src = await page.evaluate(() => window.played)
  expect(src).toMatch(/^blob:/)
  await button(page, 'Về danh sách Nâng cao').click()
  expect(await page.evaluate(() => window.revoked)).toContain(src)
  expect(await page.evaluate(() => JSON.stringify(localStorage))).not.toContain('blob:')
  await page.evaluate(() => {
    window.stops = 0
    navigator.mediaDevices.getUserMedia = () => new Promise(resolve => {
      window.grant = () => resolve({ getTracks: () => [{ stop() { window.stops++ } }] })
    })
  })
  await page.locator('[data-advanced-drill="information-gap"]').click()
  for (const hidden of [true, false]) {
    await button(drill, 'Ghi âm').click()
    await expect(button(drill, 'Hủy yêu cầu micrô')).toBeVisible()
    if (hidden) {
      await page.evaluate(() => {
        Object.defineProperty(document, 'hidden', { configurable: true, value: true })
        document.dispatchEvent(new Event('visibilitychange'))
        delete document.hidden
      })
      await expect(drill.getByRole('alert')).toContainText('Đã hủy lượt')
    } else await button(page, 'Về danh sách Nâng cao').click()
    await page.evaluate(() => window.grant())
    await expect.poll(() => page.evaluate(() => window.stops)).toBe(hidden ? 1 : 2)
  }
  expect(uploads).toEqual([])
})
