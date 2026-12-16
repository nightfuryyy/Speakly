import { expect, test } from '@playwright/test'
import { IELTS_CEFR_SOURCE } from '../src/cefrLabel.js'

for (const width of [320, 1366]) {
  test('level guidance and raw filters survive mobile/desktop and language switching at ' + width, async ({ page }) => {
    await page.setViewportSize({ width, height: 740 })
    await page.goto('/#kho-bai-noi')
    const level = page.getByRole('combobox', { name: 'Trình độ bài nói' })
    const cards = page.locator('.lessonGrid article')
    await expect(level.getByRole('option', { name: 'A2 · IELTS —' })).toHaveAttribute('value', 'A2')
    await expect(level.getByRole('option', { name: 'B1 · IELTS ≈4.0–5.0' })).toHaveAttribute('value', 'B1')
    await expect(level.getByRole('option', { name: 'B2 · IELTS ≈5.5–6.5' })).toHaveAttribute('value', 'B2')
    await expect(level).toHaveAccessibleDescription(/A2 chưa có mốc IELTS tương ứng/)
    await expect(page.getByRole('link', { name: 'Bảng đối chiếu của IELTS' })).toHaveAttribute('href', IELTS_CEFR_SOURCE)
    for (const [id, hint] of [['B1', '4.0–5.0'], ['B2', '5.5–6.5'], ['A2', 'IELTS —']]) {
      await level.selectOption(id)
      await expect(level).toHaveValue(id)
      await expect(cards.first()).toBeVisible()
      expect(await cards.locator('.shelfMeta').allTextContents()).toEqual(
        expect.arrayContaining([expect.stringContaining(hint)]))
      expect((await cards.locator('.shelfMeta').allTextContents()).every(text => text.includes(hint))).toBe(true)
    }
    await page.getByRole('combobox', { name: 'Ngôn ngữ giao diện' }).selectOption('en')
    const english = page.getByRole('combobox', { name: 'Speaking level' })
    await expect(english).toHaveValue('A2')
    await expect(english).toHaveAccessibleDescription(/no IELTS band for A2/)
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  })
}

test('AI builders expose reference labels while retaining the original CEFR values', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 720 })
  await page.goto('/')
  await page.getByRole('button', { name: 'Tạo bài luyện với AI', exact: true }).click()
  const studio = page.getByRole('dialog').getByRole('combobox', { name: 'Trình độ CEFR' })
  await studio.selectOption({ label: 'B2 · IELTS ≈5.5–6.5' })
  await expect(studio).toHaveValue('B2')
  await page.keyboard.press('Escape')
  await page.goto('/#hoi-thoai')
  await page.getByRole('button', { name: 'Tạo hội thoại với AI', exact: true }).click()
  const roleplay = page.getByRole('combobox', { name: 'Trình độ', exact: true })
  await roleplay.selectOption({ label: 'A2 · IELTS —' })
  await expect(roleplay).toHaveValue('A2')
  await expect(roleplay).toHaveAccessibleDescription(/A2 chưa có mốc IELTS tương ứng/)
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
})
