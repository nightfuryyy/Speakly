import { expect, test } from '@playwright/test'

test('switches interface languages without remounting study or changing lesson content', async ({ page }) => {
  await page.goto('/')
  const language = page.getByRole('combobox', { name: 'Ngôn ngữ giao diện' })
  await expect(page.getByRole('heading', { name: 'Luyện phát âm' })).toBeVisible()
  const lesson = await page.locator('.translation').innerText()
  await language.selectOption('en')
  await expect(page.locator('html')).toHaveAttribute('lang', 'en')
  await expect(page.getByRole('heading', { name: 'Pronunciation practice' })).toBeVisible()
  await expect(page.locator('.translation')).toHaveText(lesson)
  await page.getByRole('button', { name: 'Conversation', exact: true }).click()
  await expect(page.getByRole('button', { name: 'Type your answer' })).toBeVisible()
  await page.reload()
  await expect(page.getByRole('heading', { name: 'Conversation practice' })).toBeVisible()
  await page.getByRole('combobox', { name: 'Interface language' }).selectOption('vi')
  await expect(page.locator('html')).toHaveAttribute('lang', 'vi')
  await expect(page.getByRole('heading', { name: 'Luyện hội thoại' })).toBeVisible()
})
