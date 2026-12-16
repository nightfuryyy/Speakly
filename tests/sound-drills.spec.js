import { expect, test } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { drillOptions } from '../src/soundDrillLogic.js'

const drills = JSON.parse(readFileSync(new URL('../src/soundDrills.json', import.meta.url), 'utf8'))
const button = (scope, name) => scope.getByRole('button', { name, exact: true })

test('36 rounds support manual practice, one decision per question and restarts without microphone or remote speech', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 })
  await page.addInitScript(() => {
    window.requests = []
    navigator.mediaDevices.getUserMedia = () => { window.requests.push('mic'); throw new Error('no mic') }
    speechSynthesis.getVoices = () => [{ lang: 'en-US', localService: false }]
    speechSynthesis.speak = () => window.requests.push('remote speech')
  })
  await page.goto('/')
  const opener = button(page, 'Nhịp và âm: trọng âm, âm cuối và nối âm')
  await expect(opener).toBeInViewport()
  await opener.press('Enter')
  const modal = page.getByRole('dialog', { name: 'Trọng âm, âm cuối và nối âm' })
  for (const [key, label] of [['stress', 'Trọng âm'], ['endings', 'Âm cuối'], ['linking', 'Nối âm']]) {
    await button(modal, label).click()
    await button(modal, 'Nghe cả cụm').click()
    await expect(modal.getByRole('alert')).toContainText('giọng Anh Mỹ')
    for (const [i, row] of drills[key].entries()) {
      await expect(modal.locator('h3')).toHaveText(row.word || row.phrase)
      await expect(modal.locator('.sdFeedback')).toHaveCount(0)
      const choices = drillOptions(row)
      const chosen = choices.find(choice => (choice.index === row.answer) === (i > 0))
      await button(modal, chosen.label).press('Enter')
      await expect(modal.locator('.sdFeedback')).toContainText(row.vi.explanation)
      await expect(modal.locator('.sdFeedback')).toContainText(i === 0 ? 'Chưa đúng' : 'Đúng rồi')
      await expect(modal.locator('.sdOptions button:enabled')).toHaveCount(0)
      expect(await modal.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true)
      if (i < drills[key].length - 1) await button(modal, 'Câu tiếp').click()
    }
    await expect(modal).toContainText('11/12 lựa chọn đúng.')
    await button(modal, 'Luyện lại').click()
    await expect(modal.locator('h3')).toHaveText(drills[key][0].word || drills[key][0].phrase)
  }
  expect(await page.evaluate(() => window.requests)).toEqual([])
  await page.keyboard.press('Escape')
  await expect(opener).toBeFocused()
})
