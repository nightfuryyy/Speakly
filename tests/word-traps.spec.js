import { expect, test } from '@playwright/test'
import words from '../src/wordTrapData.js'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const title = 'Từ dễ phát âm nhầm'

test('tricky words are reachable without losing the current lesson at narrow and desktop widths', async ({ page }) => {
  await page.addInitScript(() => { speechSynthesis.getVoices = () => [] })
  for (const width of [320, 390, 1440]) {
    await page.setViewportSize({ width, height: 680 })
    await page.goto('/')
    const opener = button(page, title)
    await expect(opener).toBeInViewport()
    await opener.press('Enter')
    const modal = page.getByRole('dialog', { name: title })
    const list = modal.getByRole('combobox', { name: 'Danh sách từ' })
    await expect(list.getByRole('option')).toHaveCount(words.length)
    await expect(modal).toContainText('res-tau-rừn')
    await button(modal, 'Câu').click()
    await expect(modal).toContainText(words[0].sentence)
    await button(modal, 'Nghe chậm').click()
    await expect(modal.getByRole('alert')).toContainText('Cambridge')
    await expect(modal.getByRole('link', { name: 'Nghe từ trên Cambridge' })).toHaveAttribute('href', words[0].source)
    await modal.getByRole('searchbox').fill('thoai mai')
    await expect(list).toHaveValue('comfortable')
    await modal.getByRole('searchbox').fill('xyzzy-no-match')
    await expect(modal).toContainText('Không có từ phù hợp')
    await button(modal, 'Bỏ lọc').click()
    await modal.getByRole('combobox', { name: 'Lọc theo nhóm' }).selectOption('workplace')
    await expect(list.getByRole('option')).toHaveCount(words.filter(w => w.workplace).length)
    expect(await modal.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true)
    await page.keyboard.press('Escape')
    await expect(opener).toBeFocused()
  }
})

test('late microphone access cannot record after cancel or closing the word card', async ({ page }) => {
  await page.addInitScript(() => {
    window.stops = 0
    navigator.mediaDevices.getUserMedia = () => new Promise(resolve => {
      window.allow = () => resolve({ getTracks: () => [{ stop() { window.stops++ } }] })
    })
  })
  await page.goto('/')
  const opener = button(page, title)
  await opener.click()
  const modal = page.getByRole('dialog', { name: title })
  const record = button(modal, 'Ghi âm')
  await record.click()
  await expect(button(modal, 'Hủy')).toBeFocused()
  await expect(modal.getByRole('link', { name: 'Nghe từ trên Cambridge' })).toHaveCount(0)
  await expect(modal.getByRole('searchbox')).toBeDisabled()
  await button(modal, 'Hủy').click()
  await page.evaluate(() => window.allow())
  await expect.poll(() => page.evaluate(() => window.stops)).toBe(1)
  await expect(record).toBeFocused()
  await record.click()
  await expect(button(modal, 'Hủy')).toBeFocused()
  await page.keyboard.press('Escape')
  await page.evaluate(() => window.allow())
  await expect.poll(() => page.evaluate(() => window.stops)).toBe(2)
  await expect(opener).toBeFocused()
})
