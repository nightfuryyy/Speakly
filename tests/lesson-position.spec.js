import { test, expect } from '@playwright/test'
import { topics } from '../src/lessons.js'
const click = (page, name) => page.getByRole('button', { name, exact: true }).click()

test('reload keeps speaking sentence, film cue, reading sentence and public lesson step in this tab', async ({ page }) => {
  await page.goto('/')
  await click(page, 'Tất cả')
  await page.getByText('Làm quen', { exact: true }).click()
  await click(page, 'Câu tiếp')
  const heading = page.locator('.exercise h3')
  const sentence = await heading.innerText()
  await page.reload()
  await expect(heading).toHaveText(sentence)

  await click(page, 'Kho bài')
  await click(page, 'Theo phim')
  await page.getByLabel('Chọn phim').selectOption('1')
  await click(page, 'Câu tiếp')
  const cue = await page.locator('.sentence').innerText()
  await page.reload()
  await expect(page.getByLabel('Chọn phim')).toHaveValue('1')
  await expect(page.locator('.sentence')).toHaveText(cue)
  await expect(page.locator('.cinema .foot span')).toContainText('2 /')

  await click(page, 'Luyện đọc')
  await page.getByLabel('Chọn bài đọc').selectOption('1')
  await click(page, 'Từng câu')
  await click(page, 'Câu tiếp')
  await page.reload()
  await expect(page.getByLabel('Chọn bài đọc')).toHaveValue('1')
  await expect(page.locator('.lineControl')).toContainText('2/4')

  await click(page, 'Tài liệu của tôi')
  await page.getByLabel('Chọn bài từ tài liệu').selectOption('2')
  await click(page, 'Luyện trả lời')
  await page.reload()
  await expect(page.getByLabel('Chọn bài từ tài liệu')).toHaveValue('2')
  await expect(page.getByRole('button', { name: 'Tự trả lời', exact: true })).toHaveAttribute('aria-pressed', 'true')
})

test('private reading text is never put in history; invalid stored positions cannot break startup', async ({ page }) => {
  await page.goto('/#luyen-doc')
  await page.getByLabel('Văn bản riêng').fill('Private test example.')
  await click(page, 'Dùng đoạn này')
  await expect(page.locator('.passage')).toContainText('Private test')
  expect(await page.evaluate(() => JSON.stringify([history.state, localStorage, sessionStorage]))).not.toContain('Private test')
  await page.evaluate(() => history.replaceState({ speaklyPosition: { hash: location.hash, id: 'passage:passage-0', line: 999 } }, ''))
  await page.reload()
  await expect(page.locator('.passage')).not.toContainText('Private test')
  await expect(page.getByRole('button', { name: 'Cả đoạn', exact: true })).toHaveAttribute('aria-pressed', 'true')
})

test('a TiDB-only speaking topic is matched by ID, not by row number', async ({ page }) => {
  await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
  const one = { id: 'topic:one', exercise: { ...topics[0], name: 'A remote topic' } }
  const two = { id: 'topic:two', exercise: { ...topics[1], name: 'Another remote topic' } }
  let data = [one, two]
  await page.route('**/__speakly/content?*', route =>
    route.fulfill({ json: { kind: 'topic', items: data, next: null } }))
  await page.goto('/')
  await click(page, 'Tất cả')
  await page.getByText('A remote topic', { exact: true }).click()
  await click(page, 'Câu tiếp')
  data = []
  await page.reload()
  await expect(page.locator('.exercise h3')).toHaveText(topics[0].lines[0][0])
  expect((await page.evaluate(() => history.state.speaklyPosition)).id).toBe(one.id)
  data = [two, one]
  await page.reload()
  await expect(page.locator('.exercise h3')).toHaveText(topics[0].lines[1][0])
  expect((await page.evaluate(() => history.state.speaklyPosition)).id).toBe(one.id)
})

test('entering Speaking from a direct routine URL waits for the saved remote topic', async ({ page }) => {
  const saved = { id: 'topic:one', line: 2 }
  await page.addInitScript(position => {
    localStorage.setItem('speakly-content-source', 'tidb')
    localStorage.setItem('speakly-lesson-position', JSON.stringify(position))
  }, saved)
  const one = { id: saved.id, exercise: { ...topics[1], name: 'Remote lesson' } }
  const pending = Promise.withResolvers()
  await page.route('**/__speakly/content?*', async route => {
    const kind = new URL(route.request().url()).searchParams.get('kind')
    if (kind === 'topic') await pending.promise
    await route.fulfill({ json: { kind, items: kind === 'topic' ? [one] : [], next: null } })
  })
  await page.goto('/#nam-phut')
  await click(page.getByRole('main'), 'Luyện nói')
  const position = () => page.evaluate(() => JSON.parse(localStorage.getItem('speakly-lesson-position')))
  expect(await position()).toEqual(saved)
  pending.resolve()
  await expect(page.locator('.heroText h2')).toHaveText('Remote lesson')
  await expect(page.locator('.exercise h3')).toHaveText(one.exercise.lines[saved.line][0])
  expect(await position()).toEqual(saved)
})
