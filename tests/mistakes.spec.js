import { test, expect } from '@playwright/test'
import { readFileSync } from 'node:fs'
import { clock } from '../src/subtitles.js'

const readCatalog = (name) => JSON.parse(readFileSync(new URL(`../src/${name}.json`, import.meta.url)))
const examples = readCatalog('dialogues')
const films = [...readCatalog('films'), ...readCatalog('modernFilms')]
const key = 'speakly-dictation-mistakes'
const button = (page, name) => page.getByRole('button', { name, exact: true })

async function bundledRound(page, dialogue) {
  await expect(button(page, 'Phát đoạn nghe')).toBeVisible()
  const title = await page.locator('.dictMain .filmSelect').innerText()
  const film = films.findIndex((entry) => entry.title === title)
  const time = (await page.locator('.filmLabel').innerText()).split(' · ').at(-1)
  const clip = (dialogue ? examples.filter((x) => x.film === film) : films[film].cues).find(
    (entry) => clock(entry.start) === time,
  )
  const label = dialogue ? 'Hội thoại' : 'Một câu'
  return {
    answer: dialogue ? clip.lines.join(' ') : clip.text,
    name: `Ôn lại ${title}, ${label} · ${time}`,
  }
}

test('reopens saved single and dialogue mistakes and clears only the correctly typed retry', async ({
  page,
}) => {
  await page.addInitScript(() => {
    if (!localStorage.getItem('speakly-dictation')) {
      localStorage.setItem('speakly-dictation', JSON.stringify([{ score: 47, dialogue: true }]))
    }
  })
  await page.goto('/#nghe-chep')
  const queue = page.getByRole('region', { name: 'Ôn lỗi nghe chép' })
  await expect(page.locator('.dictHistory')).toContainText('47%')
  await expect(queue).toContainText('Các đoạn chép chưa đúng sẽ hiện ở đây')

  const dialogue = await bundledRound(page, true)
  await page.locator('#dictText').fill('practiceattemptxyz')
  await button(page, 'Chấm điểm').click()
  await expect(button(page, dialogue.name)).toBeVisible()

  await button(page, 'Một câu').click()
  const single = await bundledRound(page, false)
  await page.locator('#dictText').fill('practiceattemptxyz')
  await button(page, 'Chấm điểm').click()
  await expect(queue.getByRole('button')).toHaveCount(2)
  const saved = await page.evaluate((k) => JSON.parse(localStorage.getItem(k)), key)
  expect(saved.every((entry) => Object.keys(entry).sort().join(',') === 'key,wordIndexes')).toBe(true)
  expect(JSON.stringify(saved)).not.toContain('practiceattemptxyz')
  expect(JSON.stringify(saved)).not.toContain(dialogue.answer)

  await page.reload()
  await button(page, single.name).click()
  await expect(page.getByText('Đang ôn lỗi')).toBeVisible()
  await expect(page.locator('#dictText')).toBeEmpty()
  await expect(button(page, 'Phát đoạn nghe')).toBeVisible()
  await button(page, 'Phát đoạn nghe').click()
  await expect(button(page, 'Tạm dừng')).toBeVisible()
  await page.locator('#dictText').fill('stillincorrectxyz')
  await button(page, 'Chấm điểm').click()
  await expect(queue.getByRole('button')).toHaveCount(2)
  await button(page, 'Sửa bài').click()
  await expect(page.locator('#dictText')).toBeEmpty()
  await page.locator('#dictText').fill(single.answer)
  await button(page, 'Chấm điểm').click()
  await expect(queue.getByRole('status')).toHaveText('Đã ôn xong đoạn này.')
  await expect(button(page, single.name)).toHaveCount(0)
  await expect(button(page, dialogue.name)).toBeVisible()

  await page.reload()
  await button(page, dialogue.name).click()
  await expect(page.locator('.filmLabel')).toContainText('Đoạn hội thoại')
  await page.locator('#dictText').fill(dialogue.answer)
  await button(page, 'Chấm điểm').click()
  await expect(queue.getByRole('button')).toHaveCount(0)
})

test('reviews missed words with the current local source and offers optional fill-in-the-blank clues', async ({
  page,
}) => {
  await page.goto('/#nghe-chep')
  await button(page, 'Thêm phim').click()
  await page.getByLabel('Phim hoặc âm thanh').setInputFiles('tests/test-clip.mp4')
  await page.getByLabel('Phụ đề tiếng Anh').setInputFiles({
    name: 'test.srt',
    mimeType: 'text/plain',
    buffer: Buffer.from(
      '1\n00:00:00,010 --> 00:00:00,960\nCould I get\n\n2\n00:00:00,960 --> 00:00:02,000\nan iced latte please?',
    ),
  })
  await button(page, 'Tạo bài luyện').click()
  const hint = button(page, 'Gợi ý điền từ')
  const cloze = page.locator('#dictClozeText')
  await expect(hint).toHaveAttribute('aria-expanded', 'false')
  await expect(cloze).toBeHidden()
  await hint.click()
  await expect(cloze).toHaveText('Could I ____an iced ____ please')
  await hint.click()
  await expect(cloze).toBeHidden()

  await page.locator('#dictText').fill('Could I get iced latte please')
  await button(page, 'Chấm điểm').click()
  const retry = page.getByRole('button', { name: /Ôn lại test-clip/ })
  await expect(retry).toContainText('1 từ cần ôn')
  await page.getByLabel('Nguồn âm thanh').selectOption('all')
  await retry.click()
  await expect(page.locator('.dictMain .filmSelect')).toHaveText('test-clip')
  await expect(page.locator('.dictWordHint p')).toBeHidden()
  await page.getByText('Xem từ cần ôn').click()
  await expect(page.locator('.dictWordHint p')).toHaveText('an')
  await hint.click()
  await expect(cloze.locator('p').nth(1)).toHaveText('____ iced ____ please')

  await page.reload()
  await expect(page.getByText('Mở lại nguồn đã dùng để ôn 1 đoạn hiện chưa có sẵn.')).toBeVisible()
  await expect(retry).toHaveCount(0)
})
