import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { builtinId } from '../src/builtinIds.js'
import teacher from '../src/ipaTeacherData.js'
import words from '../src/wordTrapData.js'

const load = name => JSON.parse(readFileSync(new URL('../src/' + name + '.json', import.meta.url)))
const packs = {
  ipa: Object.entries(teacher).map(([sound, data]) => ({ sound, ...data })),
  word: words,
  vocabulary: load('workVocabularyData'),
  ...load('soundDrills'),
}
const button = (scope, name) => scope.getByRole('button', { name, exact: true })
const endpoint = '**/__speakly/content?*'

test('opt-in reads only open practice packs and traverses every page without replacing stable slots', async ({ page }) => {
  const kinds = []
  const errors = []
  page.on('pageerror', error => errors.push(error.message))
  await page.setViewportSize({ width: 320, height: 740 })
  await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
  await page.route(endpoint, route => {
    const params = new URL(route.request().url()).searchParams
    const kind = params.get('kind')
    const source = packs[kind] || []
    if (source.length) kinds.push(kind)
    const from = params.has('after') ? Number(params.get('after').split(':')[0]) + 1 : 0
    const items = structuredClone(source.slice(from, from + 24)).map(exercise => {
      if (kind === 'word') exercise.vi.trap = 'Kho mới: ' + exercise.word
      else if (kind === 'ipa') exercise.vi.name = 'Kho mới: ' + exercise.sound
      else if (kind === 'vocabulary') exercise.noteVi = 'Kho mới: ' + exercise.id
      else exercise.vi.explanation = 'Kho mới: ' + kind
      return { id: builtinId(kind, exercise), exercise }
    })
    const next = from + 24 < source.length ? from + 23 + ':' + items.at(-1).id : null
    return route.fulfill({ json: { kind, items, next, skipped: 0 } })
  })
  await page.goto('/')
  const modal = page.getByRole('dialog')
  await button(page, 'Từ dễ phát âm nhầm').click()
  await expect(modal).toContainText('100 mục từ máy chủ Speakly')
  expect(kinds).toEqual(Array(5).fill('word'))
  await modal.getByLabel('Danh sách từ').selectOption(words.at(-1).word)
  await expect(modal).toContainText('Kho mới: ' + words.at(-1).word)
  await page.keyboard.press('Escape')
  await button(page, 'Luyện phát âm IPA').click()
  await expect(modal).toContainText('Kho mới: ɪ')
  await expect(modal).toContainText('37 mục từ máy chủ Speakly')
  await page.keyboard.press('Escape')
  await button(page, 'Nhịp và âm: trọng âm, âm cuối và nối âm').click()
  await expect(modal).toContainText('36 mục từ máy chủ Speakly')
  for (const [mode, label] of [['stress', 'Trọng âm'], ['endings', 'Âm cuối'], ['linking', 'Nối âm']]) {
    await button(modal, label).click()
    await modal.locator('.sdOptions button').first().click()
    await expect(modal).toContainText('Kho mới: ' + mode)
  }
  await page.keyboard.press('Escape')
  await button(page, 'Kho bài').click()
  await button(page, 'Từ vựng theo chủ đề').click()
  const panel = page.locator('#work-vocabulary-panel')
  await expect(panel).toContainText('42 mục từ máy chủ Speakly')
  await expect(panel).toContainText('Kho mới: intro-01')
  expect(kinds.sort()).toEqual(['ipa', 'ipa', 'stress', 'endings', 'linking', 'vocabulary', 'vocabulary', ...Array(5).fill('word')].sort())
  expect(errors).toEqual([])
})

test('learner can start immediately rather than let a late page change an active target', async ({ page }) => {
  let release
  const hold = new Promise(done => { release = done })
  await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
  await page.route(endpoint, async route => {
    const kind = new URL(route.request().url()).searchParams.get('kind')
    const items = []
    if (kind === 'word') {
      await hold
      const exercise = structuredClone(words[0])
      exercise.vi.trap = 'Thông tin muộn'
      items.push({ id: builtinId('word', exercise), exercise })
    }
    await route.fulfill({ json: { kind, items, next: null, skipped: 0 } })
  })
  await page.goto('/')
  await button(page, 'Từ dễ phát âm nhầm').click()
  const modal = page.getByRole('dialog')
  await button(modal, 'Nội dung có sẵn').click()
  await button(modal, 'Câu').click()
  release()
  await expect(modal).toContainText(words[0].sentence)
  await expect(modal).toContainText(words[0].vi.trap)
  await expect(modal).not.toContainText('Thông tin muộn')
})
