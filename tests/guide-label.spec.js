import { expect, test } from '@playwright/test'
import { seedNewcomer } from './helpers/seed.js'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const text = {
  vi: {
    title: 'Trợ lý Speakly', label: 'Trợ lý', mobileTitle: 'Trợ lý ảo Speakly', mobileLabel: 'Trợ lý ảo', settings: 'Cài đặt AI', key: 'Hiện key',
    field: 'Hỏi trợ lý', record: 'Ghi âm', question: 'Nghe câu hỏi',
  },
  en: {
    title: 'Speakly assistant', label: 'Assistant', mobileTitle: 'Speakly assistant', mobileLabel: 'Assistant', settings: 'AI settings', key: 'Show key',
    field: 'Ask the assistant', record: 'Record', question: 'Listen to question',
  },
}

async function showLabel(scope, locale, mobile = true) {
  const launcher = button(scope, mobile ? locale.mobileTitle : locale.title)
  const label = launcher.getByText(mobile ? locale.mobileLabel : locale.label, { exact: true })
  await expect(label).toBeVisible()
  await expect(launcher.locator('svg')).toBeVisible()
  const measured = await label.evaluate(el => {
    const rect = el.getBoundingClientRect()
    const button = el.parentElement.getBoundingClientRect()
    const hit = document.elementFromPoint(rect.x + rect.width / 2, rect.y + rect.height / 2)
    return {
      fits: rect.left >= button.left && rect.right <= button.right && rect.height >= 11 &&
        button.width >= 44 && button.height >= 44 && button.right <= innerWidth,
      accessible: el.parentElement.contains(hit),
      viewport: innerWidth,
      label: rect.toJSON(),
      button: button.toJSON(),
    }
  })
  expect({ fits: measured.fits, accessible: measured.accessible }, JSON.stringify(measured))
    .toEqual({ fits: true, accessible: true })
  if (mobile) {
    expect(await label.evaluate(el => {
      const icon = el.parentElement.querySelector('svg').getBoundingClientRect()
      const label = el.getBoundingClientRect()
      return icon.right <= label.left &&
        Math.abs((icon.top + icon.bottom) - (label.top + label.bottom)) <= 2
    })).toBe(true)
  }
  return launcher
}

for (const [language, locale] of Object.entries(text)) {
  test.describe(language + ' touch screen', () => {
    test.use({ isMobile: true, hasTouch: true })

    test('assistant label, all five lesson tabs and settings fit on small screens', async ({ page }) => {
      await seedNewcomer(page, 'returning')
      await page.addInitScript(lang => localStorage.setItem('speakly-ui-language', lang), language)
      const nav = page.getByRole('navigation')
      const layouts = [[320, 568], [375, 667], [390, 844], [430, 932], [568, 320]]
      for (const [width, height] of layouts) {
        await page.setViewportSize({ width, height })
        await page.goto('/#thu-vien')
        const subpages = nav.getByRole('group').getByRole('button')
        await expect(subpages).toHaveCount(5)
        await page.evaluate(() => document.fonts.ready)
        if (width <= 400) await showLabel(page.locator('.headerTop'), locale)
        await page.evaluate(() => scrollTo(0, 400))
        if (width > 400) await showLabel(page.locator('.headerNavRow'), locale)
        expect(await subpages.evaluateAll(nodes => nodes.every(el => {
          const r = el.getBoundingClientRect()
          return r.width >= 44 && r.height >= 44 && r.right <= innerWidth &&
            el.contains(document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2))
        }))).toBe(true)

        await nav.locator('.groupTitle').nth(3).tap()
        await showLabel(page.locator('.headerTop'), locale)
        expect(await page.evaluate(() => [innerWidth, document.documentElement.scrollWidth, visualViewport.scale]))
          .toEqual([width, width, 1])
      }

      // Use a short landscape viewport with a real modal and keyboard focus.
      const settings = button(page, locale.settings)
      await settings.tap()
      const modal = page.getByRole('dialog')
      await button(modal, locale.key).first().tap({ trial: true })
      await modal.evaluate(el => { el.scrollTop = 0 })
      const launcher = await showLabel(modal, locale)
      await launcher.tap()
      await expect(page.getByLabel(locale.field)).toBeFocused()
      await page.keyboard.press('Escape')
      await expect(launcher).toBeFocused()
      await page.keyboard.press('Escape')
      await expect(settings).toBeFocused()
    })
  })

  test(language + ' desktop interview still offers a labeled assistant without blocking practice', async ({ page }) => {
    await page.setViewportSize({ width: 1280, height: 720 })
    await page.addInitScript(lang => localStorage.setItem('speakly-ui-language', lang), language)
    await page.goto('/#phong-van')
    await expect(page.locator('.interviewConfig')).toBeVisible()
    await page.evaluate(() => document.fonts.ready)
    await showLabel(page, locale, false)
    await button(page.getByRole('main'), locale.question).click({ trial: true })
    await button(page.getByRole('main'), locale.record).click({ trial: true })
    await page.locator('.interviewAI').click({ trial: true })
    await (await showLabel(page, locale, false)).click()
    await expect(page.getByLabel(locale.field)).toBeFocused()
    await page.keyboard.press('Escape')
    await expect(button(page, locale.title)).toBeFocused()
  })
}
