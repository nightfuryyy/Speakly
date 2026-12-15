import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { interviewTracks } from '../src/interviewBank.js'

const button = (page, name) => page.getByRole('button', { name, exact: true })
const general = interviewTracks[0]
const film = JSON.parse(readFileSync('src/films.json', 'utf8'))[0]
const pack = {
  format: 'speakly-study-1',
  lessons: [{ title: 'Late personal lesson', question: 'Do you practise every day?',
    text: 'The personal pack is now available.', tip: 'Try one sentence.', phrase: 'every day',
    meaning: 'hằng ngày' }],
}

test('a shorter TiDB film cannot replace the scene or break its controls', async ({ page }) => {
  const errors = []
  page.on('pageerror', (err) => errors.push(err.message))
  await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
  await page.route('**/__speakly/content?*', (route) => {
    const params = new URL(route.request().url()).searchParams
    const kind = params.get('kind')
    const after = params.has('after')
    const items = kind === 'film' && after
      ? [{ id: 'film:film-0', exercise: { ...film, cues: film.cues.slice(0, 1) } }] : []
    return route.fulfill({ json: { kind, items, next: kind === 'film' && !after ? '0:film:first' : null } })
  })
  await page.goto('/#phim')
  await button(page, 'Câu tiếp').click()
  await expect(page.locator('.cinema .foot span')).toHaveText('2 / ' + film.cues.length)
  await button(page, 'Tải thêm phim').click()
  await expect(page.locator('.contentStatus')).toContainText('1 mục từ máy chủ Speakly')
  await expect(page.locator('.cinema .foot span')).toHaveText('2 / ' + film.cues.length)
  await button(page, 'Câu tiếp').click()
  await expect(page.locator('.cinema .foot span')).toHaveText('3 / ' + film.cues.length)
  await page.getByLabel('Chọn phim').selectOption('1')
  await page.getByLabel('Chọn phim').selectOption('0')
  await expect(page.locator('.cinema .foot span')).toHaveText('1 / 1')
  expect(errors).toEqual([])
})

test('a delayed personal lesson pack does not interrupt an active recording', async ({ page }) => {
  await page.route('**/speakly-capabilities.json', (route) => route.fulfill({ json: { personalStudy: true } }))
  let release
  const delayed = new Promise(resolve => { release = resolve })
  await page.route('**/__speakly/study', async (route) => {
    await delayed
    await route.fulfill({ json: pack })
  })
  await page.goto('/#tai-lieu')
  await expect(page.getByRole('status')).toContainText('Đang nạp bài học')
  await button(page, 'Luyện trả lời').click()
  const currentQuestion = await page.locator('.studyLine').textContent()
  await button(page, 'Ghi âm').click()
  await expect(button(page, 'Dừng ghi âm')).toBeVisible()
  release()
  await expect(button(page, 'Dùng gói bài học cá nhân')).toBeDisabled()
  await expect(page.locator('.studyLine')).toHaveText(currentQuestion)
  await button(page, 'Dừng ghi âm').click()
  await expect(button(page, 'Ghi âm')).toBeVisible()
  await button(page, 'Dùng gói bài học cá nhân').click()
  await expect(page.locator('.studyLine')).toHaveText(pack.lessons[0].text)
})

test('Interview retains the saved TiDB topic through an outage and restores it after reconnect', async ({ page }) => {
  const remote = { ...general, id: 'remote-practice', title: 'Remote interview topic' }
  let offline = true
  await page.addInitScript(() => {
    localStorage.setItem('speakly-content-source', 'tidb')
    if (!localStorage.getItem('speakly-interview-profile'))
      localStorage.setItem('speakly-interview-profile', JSON.stringify({ trackId: 'remote-practice', remember: true }))
  })
  await page.route('**/__speakly/content?*', (route) => {
    if (offline) return route.fulfill({ status: 503, json: { error: 'not_configured' } })
    const kind = new URL(route.request().url()).searchParams.get('kind')
    const items = kind === 'interview' ? [{ id: 'interview:' + remote.id, exercise: remote }] : []
    return route.fulfill({ json: { kind, items, next: null } })
  })
  await page.goto('/#phong-van')
  const topic = page.getByRole('combobox', { name: 'Chủ đề', exact: true })
  await expect(topic).toHaveValue('general')
  await expect(page.locator('.contentStatus')).toContainText('Đang dùng bài có sẵn')
  const savedTopic = () => page.evaluate(() => JSON.parse(localStorage.getItem('speakly-interview-profile')).trackId)
  expect(await savedTopic()).toBe(remote.id)
  offline = false
  await page.reload()
  await expect(topic).toHaveValue(remote.id)
  expect(await savedTopic()).toBe(remote.id)
})

test('the five-minute routine stays on its recording step when a personal pack arrives', async ({ page }) => {
  let resolveCaps
  const delayedCaps = new Promise(resolve => { resolveCaps = resolve })
  await page.route('**/speakly-capabilities.json', async route => {
    await delayedCaps
    await route.fulfill({ json: { personalStudy: true } })
  })
  await page.route('**/__speakly/study', route => route.fulfill({ json: pack }))
  await page.goto('/#nam-phut')
  await button(page, 'Nghe mẫu').click()
  await button(page, 'Sang bước ghi âm').click()
  await button(page, 'Ghi âm').click()
  await expect(button(page, 'Dừng ghi âm')).toBeVisible()
  resolveCaps()
  await expect(button(page, 'Dùng gói bài học cá nhân')).toBeDisabled()
  await expect(button(page, 'Dừng ghi âm')).toBeVisible()
  await expect(page.locator('[data-guide-step]')).toHaveAttribute('data-guide-step', 'record')
})
