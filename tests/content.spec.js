import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { topics } from '../src/lessons.js'
import { studyLessons } from '../src/studyLessons.js'

const song = JSON.parse(readFileSync('src/songs.json', 'utf8'))[0]
const button = (page, name) => page.getByRole('button', { name, exact: true })

test('opt-in, song search, practice, reload, saved reviews and switching back', async ({ page }) => {
  const lyric = 'Lấp lánh trên trời cao, sao nhỏ ơi!'
  const lesson = 'We review the work together.'
  const translation = 'Cho mình một cốc latte đá nhé!'
  const data = {
    song: [{ id: 'song:' + song.id, exercise: { ...song, lines: [{ ...song.lines[0], vi: lyric }, ...song.lines.slice(1)] } }],
    lesson: [{ id: 'lesson:work0', exercise: { ...studyLessons[0], text: lesson } }],
    topic: [{ id: 'topic:topic-0', exercise: { ...topics[0], lines: topics[0].lines.map(([en, ipa, vi, tip], i) => [en, ipa, i ? vi : translation, tip]) } }],
  }
  const kinds = []
  await page.route('**/__speakly/content?*', route => {
    const kind = new URL(route.request().url()).searchParams.get('kind')
    kinds.push(kind)
    return route.fulfill({ json: { kind, items: data[kind] || [], next: null, skipped: 0 } })
  })
  await page.goto('/')
  await button(page, 'Lưu câu').click()
  await button(page, 'Kho bài').click()
  expect(kinds).toEqual([])
  await button(page, 'Bài học từ máy chủ Speakly').click()
  await expect(page.getByText(/2 mục từ máy chủ Speakly.*dùng bản có sẵn/)).toBeVisible()
  expect(kinds.sort()).toEqual(['film', 'song', 'topic'])
  await page.getByLabel('Tìm trong thư viện').fill('lap lanh tren troi cao')
  await page.getByRole('button', { name: /Twinkle.*Dòng 1/ }).click()
  await expect(page.locator('.songLine[aria-current]')).toContainText(lyric)
  await button(page, 'Điền từ').click()
  await button(page, 'star').click()
  await expect(page.getByText('Đã điền đúng 1/2 từ')).toBeVisible()
  await button(page, 'Ôn tập').click()
  await expect(page.getByRole('heading', { name: translation })).toBeVisible()
  await button(page, 'Kho bài').click()
  await button(page, 'Luyện đọc').click()
  await button(page, 'Tài liệu của tôi').click()
  await expect(page.getByText(lesson, { exact: true })).toBeVisible()
  await page.reload()
  await expect(page.getByText(lesson, { exact: true })).toBeVisible()
  await button(page, 'Đổi nguồn').click()
  await button(page, 'Nội dung có sẵn').click()
  await button(page, 'Hôm nay').click()
  await expect(page.getByText(topics[0].lines[0][2])).toBeVisible()
  await expect(button(page, 'Câu đã lưu 1')).toBeVisible()
})

test('a missing binding visibly falls back and allows offline practice on mobile', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 740 })
  await page.route('**/__speakly/content?*', route =>
    route.fulfill({ status: 503, json: { error: 'not_configured' } }))
  await page.goto('/#thu-vien')
  await button(page, 'Bài học từ máy chủ Speakly').click()
  await expect(page.getByText(/chưa có nguồn bài học.*Đang dùng bài có sẵn/)).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  await button(page, 'Bài hát').click()
  await expect(button(page, 'Nghe câu hát 1')).toBeVisible()
})

test('loading a shorter topic on a later page cannot replace the current conversation', async ({ page }) => {
  const errors = []
  page.on('pageerror', error => errors.push(error.message))
  await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
  await page.route('**/__speakly/content?*', route => {
    const second = new URL(route.request().url()).searchParams.has('after')
    const item = { ...topics[0], questions: topics[0].questions.slice(0, 1) }
    return route.fulfill({ json: { kind: 'topic', next: second ? null : '0:topic:first',
      items: second ? [{ id: 'topic:topic-0', exercise: item }] : [] } })
  })
  await page.goto('/#hoi-thoai')
  await button(page, 'Lượt tiếp').click()
  await button(page, 'Tải thêm chủ đề').click()
  await expect(page.locator('.contentStatus')).toContainText('1 mục từ máy chủ Speakly')
  await expect(page.locator('.exercise h3')).toHaveText(topics[0].questions[1].en)
  await button(page, 'Lượt tiếp').click()
  await expect(page.locator('.exercise h3')).toHaveText(topics[0].questions[2].en)
  await button(page, 'Luyện nói').click()
  await button(page, 'Hội thoại').click()
  await expect(button(page, 'Kết thúc')).toBeVisible()
  expect(errors).toEqual([])
})

test('a dialogue arriving before its TiDB-only film is available after loading that film', async ({ page }) => {
  const film = { ...JSON.parse(readFileSync('src/films.json', 'utf8'))[0], title: 'Page two film' }
  const { film: unused, ...clip } = JSON.parse(readFileSync('src/dialogues.json', 'utf8'))[0]
  await page.addInitScript(() => localStorage.setItem('speakly-content-source', 'tidb'))
  await page.route('**/__speakly/content?*', route => {
    const params = new URL(route.request().url()).searchParams
    const kind = params.get('kind')
    const items = kind === 'dialogue'
      ? [{ id: 'dialogue:extra', exercise: { ...clip, filmId: 'film:extra' } }]
      : params.has('after') ? [{ id: 'film:extra', exercise: film }] : []
    const next = kind === 'film' && !items.length ? '0:film:first' : null
    return route.fulfill({ json: { kind, items, next } })
  })
  await page.goto('/#nghe-chep')
  await button(page, 'Tải thêm phim').click()
  await page.locator('#library').selectOption({ label: film.title })
  await expect(page.locator('.dictMain .filmSelect')).toHaveText(film.title)
  await expect(page.locator('#dictText')).toBeVisible()
})
