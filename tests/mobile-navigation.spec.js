import { expect, test } from '@playwright/test'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const nav = page => page.getByRole('navigation')

async function scrollPastBrand(page) {
  await page.evaluate(() => window.scrollTo(0, 400))
  expect(await page.evaluate(() => window.scrollY)).toBeGreaterThan(64)
}

// A visible bounding box alone won't catch another element covering a tab.
async function checkNav(page, inset = 0) {
  const row = page.locator('.headerNavRow')
  const box = await row.boundingBox()
  expect(box.y).toBeCloseTo(inset, 0)
  expect(box.height).toBeLessThanOrEqual(90)
  const blocked = await nav(page).getByRole('button').evaluateAll(buttons => buttons.filter(b => {
    const r = b.getBoundingClientRect()
    const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
    const label = document.createRange()
    label.selectNodeContents(b)
    return !b.contains(hit) || r.width < 44 || r.height < 40 ||
      (b.classList.contains('groupTitle') && label.getBoundingClientRect().height > 24) ||
      b.scrollWidth > b.clientWidth + 1 || b.scrollHeight > b.clientHeight + 1 ||
      r.left < 0 || r.right > document.documentElement.clientWidth
  }).map(b => b.textContent))
  expect(blocked).toEqual([])
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true)
}

for (const language of ['vi', 'en']) {
  test('mobile tabs stay readable and tappable after scrolling and rotating: ' + language, async ({ page }) => {
    await page.goto('/#thu-vien')
    await page.locator('.uiLanguagePicker').selectOption(language)
    const lessons = button(nav(page), language === 'vi' ? 'Kho bài' : 'Lessons')
    await expect(lessons).toHaveAttribute('aria-current', 'true')
    await expect(nav(page).getByRole('button')).toHaveCount(10)
    await page.evaluate(() => document.fonts.ready)
    for (const [width, height] of [[320, 568], [375, 667], [390, 844], [390, 680], [430, 932], [844, 390], [568, 320]]) {
      await page.setViewportSize({ width, height })
      await scrollPastBrand(page)
      await checkNav(page)
    }
    await button(nav(page), language === 'vi' ? 'Nghe chép' : 'Dictation').click()
    await expect(page).toHaveURL(/#nghe-chep$/)
    await expect(nav(page).locator('[aria-current="page"]')).toHaveText(language === 'vi' ? 'Nghe chép' : 'Dictation')
    expect(await page.evaluate(() => window.scrollY)).toBe(0)
  })
}

test('navigation, keyboard focus and scroll targets clear the safe area and each other', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 680 })
  await page.goto('/')
  const today = button(nav(page), 'Hôm nay')
  await expect(today).toBeVisible()
  await page.evaluate(() => document.documentElement.style.setProperty('--safe-top', '28px'))
  await scrollPastBrand(page)
  await checkNav(page, 28)
  await today.focus()
  await page.keyboard.press('Tab')
  const lessons = button(nav(page), 'Kho bài')
  await expect(lessons).toBeFocused()
  await expect(lessons).toHaveCSS('outline-style', 'solid')
  const sample = button(page.getByRole('main'), 'Nghe mẫu')
  await sample.evaluate(el => el.scrollIntoView({ block: 'start' }))
  const row = await page.locator('.headerNavRow').boundingBox()
  expect((await sample.boundingBox()).y).toBeGreaterThan(row.y + row.height)
  await button(nav(page), 'Nâng cao').click()
  await expect(page.locator('.advancedCards').first()).toBeVisible()
  await scrollPastBrand(page)
  await checkNav(page, 28)
  expect((await nav(page).boundingBox()).height).toBeLessThanOrEqual(46)
})

test('Guide clears the next sentence and IPA pairing controls, even in short windows', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 })
  await page.goto('/')
  const toggle = button(page, 'Trợ lý Speakly')
  const next = button(page, 'Câu tiếp')
  await expect(next).toBeVisible()
  await page.evaluate(() => document.fonts.ready)
  const box = await next.boundingBox()
  expect(box.x + box.width).toBeLessThanOrEqual((await toggle.boundingBox()).x)
  const ipa = button(page, 'Luyện phát âm IPA')
  await ipa.click()
  const modal = page.getByRole('dialog')
  const pairButton = button(modal, 'Cặp từ tiếp')
  // Scroll after the IPA chunk has loaded, not while its fallback is showing.
  await expect(pairButton).toBeVisible()
  await modal.evaluate(el => { el.scrollTop = el.scrollHeight })
  const pair = await pairButton.boundingBox()
  expect(pair.y + pair.height).toBeLessThanOrEqual((await toggle.boundingBox()).y)
  await pairButton.click({ trial: true })
  await toggle.click()
  await expect(page.getByLabel('Hỏi trợ lý')).toBeFocused()
  await button(modal, 'Đóng trợ lý').click()
  await page.keyboard.press('Escape')
  await expect(ipa).toBeFocused()
  await page.setViewportSize({ width: 568, height: 320 })
  await toggle.click()
  const panel = page.locator('.guidePanel')
  for (const [width, height] of [[568, 320], [320, 252]]) {
    await page.setViewportSize({ width, height })
    const area = await panel.boundingBox()
    for (const control of [button(panel, 'Đóng trợ lý'), page.getByLabel('Hỏi trợ lý')]) {
      const r = await control.boundingBox()
      expect(r.y).toBeGreaterThanOrEqual(area.y)
      expect(r.y + r.height).toBeLessThanOrEqual(area.y + area.height)
    }
  }
  await button(panel, 'Đóng trợ lý').click()
  await expect(toggle).toBeFocused()
})

test('the floating Guide leaves room for lesson actions across practice modes', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 })
  for (const hash of ['', '#hoi-thoai', '#phong-van', '#nghe-chep', '#phim']) {
    await page.goto('/' + hash)
    const last = page.locator('main .training .foot button:last-child')
    await expect(last).toBeVisible()
    for (const lang of ['vi', 'en']) {
      await page.locator('.uiLanguagePicker').selectOption(lang)
      await page.evaluate(() => document.fonts.ready)
      const action = await last.boundingBox()
      const launcher = await page.locator('.guideToggle').boundingBox()
      expect(action.x + action.width, hash + ' ' + lang).toBeLessThanOrEqual(launcher.x)
    }
  }
})
