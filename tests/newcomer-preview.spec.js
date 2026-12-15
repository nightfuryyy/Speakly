import { test, expect } from '@playwright/test'

test('developer preview swaps learner fixtures and restores the real local state on exit', async ({ page }) => {
  await page.goto('/')
  const sample = { days: {}, done: ['2-2'] }
  await page.evaluate(value => localStorage.setItem('speakly-stats', JSON.stringify(value)), sample)
  await page.goto('/?preview=returning')
  const state = key => page.evaluate(key => JSON.parse(localStorage.getItem(key)), key)
  expect(await state('speakly-five-minute')).toMatchObject({ active: { id: 'scene-appointment', step: 2 } })
  await page.goto('/?preview=new')
  const hasSample = await page.evaluate(() => JSON.parse(localStorage.getItem('speakly-stats') || '{}').done?.length > 0)
  expect(hasSample).toBe(false)
  await expect(page.getByRole('button', { name: 'Nghe mẫu', exact: true })).toBeVisible()
  await page.goto('/')
  expect(await state('speakly-stats')).toEqual(sample)
})
