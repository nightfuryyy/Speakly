import { expect, test } from '@playwright/test'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const nav = page => page.getByRole('navigation')

async function scrollPastBrand(page) {
  await page.evaluate(() => window.scrollTo(0, 400))
  expect(await page.evaluate(() => window.scrollY)).toBeGreaterThan(64)
}

// A visible bounding box alone won't catch another element covering a tab.
async function checkNav(page, inset = 0, bottom = 0) {
  const row = page.locator('.headerNavRow')
  const box = await row.boundingBox()
  expect(box.y).toBeCloseTo(inset, 0)
  expect(box.height).toBeLessThanOrEqual(48)
  const dock = nav(page).locator('.primaryNav')
  const tabs = dock.getByRole('button')
  await expect(tabs).toHaveCount(5)
  await expect(dock.locator('[aria-current]')).toHaveCount(1)
  const bounds = await dock.boundingBox()
  expect(bounds.y + bounds.height).toBe(page.viewportSize().height)
  expect(bounds.height - bottom).toBeLessThanOrEqual(64)
  for (const tab of await tabs.all()) {
    const rect = await tab.boundingBox()
    expect(rect.y + rect.height).toBe(page.viewportSize().height - bottom)
    await expect(tab.locator('svg')).toBeVisible()
  }
  const blocked = await nav(page).getByRole('button').evaluateAll(buttons => buttons.filter(b => {
    const r = b.getBoundingClientRect()
    const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
    const label = document.createRange()
    label.selectNodeContents(b.lastChild)
    return !b.contains(hit) || r.width < 44 || r.height < 44 ||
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
  await page.evaluate(() => {
    document.documentElement.style.setProperty('--safe-top', '28px')
    document.documentElement.style.setProperty('--safe-bottom', '34px')
  })
  await scrollPastBrand(page)
  await checkNav(page, 28, 34)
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
  await checkNav(page, 28, 34)
  expect((await nav(page).boundingBox()).height).toBeLessThanOrEqual(46)
})

test('Guide clears the next sentence and IPA pairing controls, even in short windows', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 })
  await page.goto('/')
  const toggle = button(page, /^Trợ lý(?: ảo)? Speakly$/)
  const next = button(page, 'Câu tiếp')
  await expect(next).toBeVisible()
  await page.evaluate(() => document.fonts.ready)
  await expect(page.locator('.headerNavRow .guideToggle')).toBeVisible()
  await next.click({ trial: true })
  const ipa = button(page, 'Luyện phát âm IPA')
  await ipa.click()
  const modal = page.getByRole('dialog')
  const pairButton = button(modal, 'Cặp từ tiếp')
  // Scroll after the IPA chunk has loaded, not while its fallback is showing.
  await expect(pairButton).toBeVisible()
  await modal.evaluate(el => { el.scrollTop = el.scrollHeight })
  const pair = await pairButton.boundingBox()
  const assistant = await toggle.boundingBox()
  expect(assistant.y + assistant.height).toBeLessThanOrEqual(pair.y)
  await expect(modal.locator('.modalTitle .guideToggle')).toBeVisible()
  await pairButton.click({ trial: true })
  await toggle.click()
  await expect(page.getByLabel('Hỏi trợ lý')).toBeFocused()
  await button(modal, 'Đóng trợ lý').click()
  await page.keyboard.press('Escape')
  await expect(ipa).toBeFocused()
  await page.setViewportSize({ width: 568, height: 320 })
  await toggle.click()
  const panel = page.locator('.guidePanel')
  for (const [width, height] of [[568, 320], [568, 176], [320, 252]]) {
    await page.setViewportSize({ width, height })
    const area = await panel.boundingBox()
    expect(area.y).toBeGreaterThanOrEqual(0)
    expect(area.y + area.height).toBeLessThanOrEqual((await page.locator('.primaryNav').boundingBox()).y)
    for (const control of [button(panel, 'Đóng trợ lý'), page.getByLabel('Hỏi trợ lý')]) {
      const r = await control.boundingBox()
      expect(r.y).toBeGreaterThanOrEqual(area.y)
      expect(r.y + r.height).toBeLessThanOrEqual(area.y + area.height)
    }
  }
  await button(panel, 'Đóng trợ lý').click()
  await expect(toggle).toBeFocused()
})

async function reachable(control) {
  await expect(control).toBeVisible()
  await control.evaluate(el => el.scrollIntoView({ block: 'end', behavior: 'instant' }))
  const visible = await control.evaluate(el => {
    const r = el.getBoundingClientRect()
    const dock = document.querySelector('.primaryNav').getBoundingClientRect()
    const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
    return el.contains(hit) && r.bottom <= dock.top && r.width >= 44 && r.height >= 44
  })
  expect(visible, await control.evaluate(el => el.outerHTML.slice(0, 150))).toBe(true)
}

test('small phones keep lesson controls together and clear of the dock', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 })
  for (const hash of ['', '#hoi-thoai', '#phong-van', '#nghe-chep', '#phim', '#luyen-doc']) {
    await page.goto('/' + hash)
    if (hash === '#luyen-doc') await button(page, 'Từng câu').click()
    const main = page.getByRole('main')
    const speed = main.locator('.rate').first()
    await expect(speed).toBeVisible()
    for (const lang of ['vi', 'en']) {
      await page.locator('.uiLanguagePicker').selectOption(lang)
      await page.evaluate(() => document.fonts.ready)
      const sample = main.locator(hash === '#nghe-chep' ? '.playExtras button' : '.tools .sample').first()
      await reachable(sample)
      await reachable(speed)
      expect((await sample.boundingBox()).y, hash + lang).toBeCloseTo((await speed.boundingBox()).y, 0)
      if (hash === '#luyen-doc') await reachable(main.locator('.lineControl button').last())
      else await reachable(main.locator('.training .foot button:last-child'))
      if (hash === '#phong-van') await reachable(main.locator('.interviewHelp summary'))
      if (hash === '#phim') await reachable(main.locator('.filmSelect select'))
      if (hash === '#nghe-chep') await reachable(main.locator('.playExtras button').last())
      expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320)
    }
    await page.locator('.uiLanguagePicker').selectOption('vi')
  }
})

test('bottom navigation keeps history and focused sentence after leaving a long lesson', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 })
  await page.goto('/')
  await expect(button(page, 'Ghi âm')).toBeVisible()
  await page.evaluate(() => document.fonts.ready)
  const mic = await button(page, 'Ghi âm').boundingBox()
  expect(mic.y + mic.height).toBeLessThanOrEqual((await page.locator('.primaryNav').boundingBox()).y)
  await button(page, 'Câu tiếp').click()
  await page.evaluate(() => window.scrollTo(0, document.body.scrollHeight))
  await page.locator('.siteFooterAuthor').click({ trial: true })
  await button(nav(page), 'Kho bài').click()
  await button(nav(page), 'Nghe chép').click()
  await page.goBack()
  await expect(page).toHaveURL(/#thu-vien$/)
  await page.goBack()
  await expect(page.getByRole('main')).toContainText('Câu 2/8')
  await expect(button(nav(page), 'Hôm nay')).toHaveAttribute('aria-current', 'true')
  await page.goForward()
  await expect(button(nav(page), 'Kho bài')).toHaveAttribute('aria-current', 'true')
  await page.setViewportSize({ width: 1280, height: 720 })
  await scrollPastBrand(page)
  expect((await page.locator('.headerNavRow').boundingBox()).y).toBe(0)
  await expect(page.locator('.primaryNav svg').first()).toBeHidden()
  await expect(page.locator('header .guideToggle')).toHaveCount(0)
})

test('assistant clears an overlay keyboard, including when the visual viewport pans', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto('/')
  await button(page, /^Trợ lý(?: ảo)? Speakly$/).click()
  await page.evaluate(() => {
    Object.defineProperties(visualViewport, { height: { value: 340 }, offsetTop: { value: 84 } })
    visualViewport.dispatchEvent(new Event('resize'))
  })
  const panel = await page.locator('.guidePanel').boundingBox()
  const dock = await page.locator('.primaryNav').boundingBox()
  expect(panel.y).toBeGreaterThanOrEqual(84)
  expect(panel.y + panel.height).toBeLessThanOrEqual(dock.y)
  expect(dock.y + dock.height).toBe(424)
  await page.getByLabel('Hỏi trợ lý').fill('Hello')
  await button(page, 'Gửi câu hỏi').click({ trial: true })
  await button(page, 'Đóng trợ lý').click()
  expect(await page.evaluate(() => document.documentElement.style.getPropertyValue('--keyboard-inset'))).toBe('')
})

test('settings toolbar and Guide do not mask the key visibility control', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 })
  await page.goto('/')
  await button(page, 'Cài đặt AI').click()
  const modal = page.getByRole('dialog')
  await modal.evaluate(el => { el.scrollTop = 377 })
  await button(modal, 'Hiện key').first().click({ trial: true })
  await button(modal, /^Trợ lý(?: ảo)? Speakly$/).click()
  await expect(page.getByLabel('Hỏi trợ lý')).toBeFocused()
  await page.keyboard.press('Escape')
  await expect(button(modal, /^Trợ lý(?: ảo)? Speakly$/)).toBeFocused()
  await page.keyboard.press('Escape')
  await expect(button(page, 'Cài đặt AI')).toBeFocused()
})

test('an open Guide does not cover settings and keeps its conversation when reopened', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 720 })
  await page.goto('/#hoi-thoai')
  await button(page, /^Trợ lý(?: ảo)? Speakly$/).click()
  const question = 'Tôi nên học tiếng Anh thế nào?'
  const input = page.getByLabel('Hỏi trợ lý')
  await input.fill(question)
  await input.press('Enter')
  await expect(page.locator('.guideLine.assistant')).toBeVisible()
  const settings = button(page, 'Cài đặt AI')
  await settings.click()
  const modal = page.getByRole('dialog')
  await expect(modal.locator('.guidePanel')).toBeHidden()
  await button(modal, 'Giọng đọc và khóa Gemini, Groq').click()
  await button(modal, /^Trợ lý(?: ảo)? Speakly$/).click()
  await expect(input).toBeFocused()
  await expect(modal.locator('.guideLog')).toContainText(question)
  await page.keyboard.press('Escape')
  await page.keyboard.press('Escape')
  await expect(settings).toBeFocused()
})

test.describe('mobile browser viewport', () => {
  test.use({ isMobile: true, hasTouch: true, viewport: { width: 320, height: 568 } })

  test('returning learner can use all groups without auto-shrinking the viewport', async ({ page }) => {
    await page.addInitScript(() => {
      const days = {}
      const now = new Date()
      for (let i = 0; i < 1000; i++) {
        days[[now.getFullYear(), now.getMonth() + 1, now.getDate()].join('-')] = 1
        now.setDate(now.getDate() - 1)
      }
      localStorage.setItem('speakly-stats', JSON.stringify({ days, done: [] }))
    })
    await page.goto('/')
    await page.locator('.uiLanguagePicker').selectOption('en')
    await page.evaluate(() => document.fonts.ready)
    for (const label of ['Progress', 'Advanced', 'Lessons', 'Review', 'Today']) {
      const tab = button(nav(page), label)
      await tab.tap()
      await expect(tab).toHaveAttribute('aria-current', 'true')
      expect(await page.evaluate(() => innerWidth)).toBe(320)
      expect(await page.evaluate(() => visualViewport.scale)).toBe(1)
      await expect(page.locator('.guideToggle')).toBeInViewport({ ratio: 1 })
    }
    for (const name of ['Speaking', 'Conversation']) {
      const target = button(nav(page), name)
      expect(await target.evaluate(el => {
        const label = document.createRange()
        label.selectNodeContents(el.lastChild)
        return label.getClientRects().length
      })).toBe(1)
    }
  })
})
