import { expect, test } from '@playwright/test'
import { seedNewcomer } from './helpers/seed.js'

const button = (page, name) => page.getByRole('button', { name, exact: true })

for (const mode of ['new', 'returning']) {
  test('assistant clears visible controls and hides during recording: ' + mode, async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await seedNewcomer(page, mode)
    await page.goto('/')
    const assistant = button(page, /^Trợ lý(?: ảo)? Speakly$/)
    await expect(assistant).toBeVisible()
    await page.evaluate(() => document.fonts.ready)
    expect(await assistant.evaluate(toggle => {
      const a = toggle.getBoundingClientRect()
      return [...document.querySelectorAll('main button, main a, main p, main small, main label')].filter(el => {
        const b = el.getBoundingClientRect()
        return b.width && b.height && a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top
      }).map(el => el.innerText)
    })).toEqual([])
    await button(page, 'Ghi âm').click()
    await expect(button(page, 'Dừng ghi âm')).toBeVisible()
    await expect(assistant).toBeHidden()
    await button(page, 'Dừng ghi âm').click()
    await expect(assistant).toBeVisible()
  })
}

test('sample words and create-card controls are easy to tap, with a single active underline', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto('/')
  const words = page.getByRole('button', { name: /^Nghe từ / })
  await expect(words.first()).toBeVisible()
  for (const target of [...await words.all(), button(page, 'Tạo flashcard')]) {
    const box = await target.boundingBox()
    expect(Math.min(box.height, box.width)).toBeGreaterThanOrEqual(44)
  }
  const word = words.first()
  await expect(word).toHaveCSS('text-decoration-style', 'dotted')
  await word.hover()
  await expect(word).toHaveCSS('text-decoration-style', 'solid')
  await expect(word).toHaveCSS('border-bottom-width', '0px')
})

// The native language selector intentionally retains the Vietnamese autonym
// so someone who speaks Vietnamese can always identify their language.
const vietnamese = /[àáảãạăắằặẵẳâấầẩẫậđèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵ]/iu
async function expectEnglish(page) {
  const text = await page.evaluate(() => document.body.innerText)
  const untranslated = text.normalize('NFC').replaceAll('Tiếng Việt', '').split('\n').filter(line => vietnamese.test(line))
  expect(untranslated, page.url()).toEqual([])
  expect(text).not.toMatch(/\b1 \w+s\b|\b1 (?:dictation clips|new cards|sentences to review)\b/i)
}
for (const mode of ['new', 'returning']) {
  test('English interface and built-in content: ' + mode, async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await seedNewcomer(page, mode)
    await page.goto('/')
    await page.getByRole('combobox', { name: 'Ngôn ngữ giao diện' }).selectOption('en')
    await expect(page.getByRole('heading', { name: 'At a coffee shop' })).toBeVisible()
    await expectEnglish(page)
    await button(page, 'Choose a topic').click()
    await expect(page.getByRole('dialog')).toBeVisible()
    await expectEnglish(page)
    await page.keyboard.press('Escape')
    await page.goto('/#hoi-thoai')
    await expect(button(page, 'Type your answer')).toBeVisible()
    await expectEnglish(page)
    await page.goto('/#phong-van')
    await page.getByText('Translation & hints', { exact: true }).click()
    await expect(button(page, 'Show translation')).toBeVisible()
    await expectEnglish(page)
    await page.goto('/#tien-do')
    await expect(page.getByText('Hotel check-in', { exact: true })).toBeVisible()
    await expectEnglish(page)
  })
}
