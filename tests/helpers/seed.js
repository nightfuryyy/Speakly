import { newcomerFixtures } from '../../src/newcomerPreview.js'

export async function seedNewcomer(page, mode, overrides = {}) {
  await page.addInitScript((data) => {
    // Only seed once in this tab; reload tests must keep real progression.
    if (sessionStorage.getItem('test-newcomer-seeded')) return
    sessionStorage.setItem('test-newcomer-seeded', '1')
    for (const [key, value] of Object.entries(data)) {
      if (value === null) localStorage.removeItem(key)
      else localStorage.setItem(key, JSON.stringify(value))
    }
  }, { ...newcomerFixtures(mode), ...overrides })
}
