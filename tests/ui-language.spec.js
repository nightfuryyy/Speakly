import { expect, test } from '@playwright/test'

test('switches interface languages without remounting study or changing lesson content', async ({ page }) => {
  await page.goto('/')
  const language = page.getByRole('combobox', { name: 'Ngôn ngữ giao diện' })
  await expect(page.getByRole('heading', { name: 'Luyện phát âm' })).toBeVisible()
  const author = name => page.getByRole('contentinfo').getByRole('link', { name, exact: true })
  const checkAuthorLink = async (name) => {
    const link = author(name)
    await expect(link).toBeVisible()
    await expect(link).toHaveAttribute('href', 'https://www.linkedin.com/in/nguyenquan3007/')
    await expect(link).toHaveAttribute('target', '_blank')
    await expect(link).toHaveAttribute('rel', 'noopener noreferrer')
  }
  await checkAuthorLink('Tác giả: QuanNDbk98')
  const lesson = await page.locator('.translation').innerText()
  await language.selectOption('en')
  await expect(page.locator('html')).toHaveAttribute('lang', 'en')
  await expect(page.getByRole('heading', { name: 'Pronunciation practice' })).toBeVisible()
  await checkAuthorLink('Author: QuanNDbk98')
  await expect(page.getByText(lesson)).toHaveCount(0)
  await page.getByRole('button', { name: 'Show translation' }).click()
  await expect(page.getByText(lesson)).toBeVisible()
  await page.getByRole('button', { name: 'Conversation', exact: true }).click()
  await expect(page.getByRole('button', { name: 'Type your answer' })).toBeVisible()
  await page.reload()
  await expect(page.getByRole('heading', { name: 'Conversation practice' })).toBeVisible()
  await page.getByRole('combobox', { name: 'Interface language' }).selectOption('vi')
  await expect(page.locator('html')).toHaveAttribute('lang', 'vi')
  await expect(page.getByRole('heading', { name: 'Luyện hội thoại' })).toBeVisible()
})

test('English practice actions, dynamic review interval, accessibility and clearing storage', async ({page, context}) => {
  const action = name => page.getByRole('button', { name, exact: true })
  await page.setViewportSize({width: 320, height: 740})
  await page.goto('/#nam-phut')
  await page.locator('.uiLanguagePicker').selectOption('en')
  await expect(action('Continue to recording')).toBeVisible()
  await page.evaluate(() => localStorage.setItem('speakly-five-minute', JSON.stringify({
    active: { id: 'work0#0', step: 3 }, reviews: { 'work0#0': '2020-01-01' }, intervals: { 'work0#0': 3 },
  })))
  await page.reload()
  await expect(action('Schedule review in 7 days')).toBeVisible()
  await page.goto('/#bai-hat')
  await expect(action('Play sung line 1')).toBeVisible()
  await expect(action('Read line 2 aloud')).toBeVisible()
  await action('Fill in the blanks').click()
  await expect(page.getByRole('group', {name: 'Fill in the blank on line 1'})).toBeVisible()
  await expect(page.getByText('Correct answers: 0/2')).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  const other = await context.newPage()
  await other.goto('/')
  await other.evaluate(() => localStorage.clear())
  await expect(page.locator('html')).toHaveAttribute('lang', 'vi')
  await expect(action('Điền từ')).toBeVisible()
})

test('English AI disclosures and destructive backup prompt are explicit', async ({ page }) => {
  await page.goto('/#tien-do')
  await page.locator('.uiLanguagePicker').selectOption('en')
  await page.getByRole('button', {name: 'AI settings', exact: true}).click()
  const modal = page.getByRole('dialog')
  await expect(modal).toContainText('your data is sent to the provider')
  await expect(modal).toContainText('project with billing disabled')
  await modal.getByRole('button', {name: 'Close', exact: true}).click()
  const dialog = page.waitForEvent('dialog')
  const upload = page.locator('.dataBackup input[type=file]').setInputFiles({
    name:'test.json', mimeType:'application/json',
    buffer:Buffer.from(JSON.stringify({format:'speakly-backup-1',data:{'speakly-stars':['0-0'],'speakly-rate':1}})),
  })
  const prompt = await dialog
  expect(prompt.message()).toContain('replace 2 existing study data groups')
  await prompt.dismiss()
  await upload
  expect(await page.evaluate(() => localStorage.getItem('speakly-stars') || '')).not.toContain('0-0')
})
