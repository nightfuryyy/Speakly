import { expect, test } from '@playwright/test'
import { starterExamples } from '../src/studyLessons.js'

const freshLabel = (used = 0) => (starterExamples.length - used) + ' thẻ mới'

test('flashcards reveal lesson phrases, reverse typing practice, and retain the review schedule', async ({
  page,
}) => {
  await page.goto('/#flashcard')
  const study = page.getByRole('region', { name: 'Flashcard', exact: true })
  await expect(study.getByRole('heading', { name: 'Could I get an iced latte, please?' })).toBeVisible()
  await study.getByRole('button', { name: 'Lật xem đáp án' }).click()
  await expect(
    study.getByRole('heading', { name: 'Cho tôi một ly latte đá được không ạ?' }),
  ).toBeVisible()
  await expect(study.getByText('Could I get an iced tea, please?')).toBeVisible()
  await study.getByRole('button', { name: 'Nhớ rồi' }).click()
  await expect(study.getByText(freshLabel(1), { exact: true })).toBeVisible()

  await page.reload()
  await expect(study.getByRole('heading', { name: 'Can I pay by card?' })).toBeVisible()
  await study.getByRole('button', { name: 'Đổi chiều thẻ' }).click()
  await study.getByRole('button', { name: 'Gõ đáp án', exact: true }).click()
  await expect(study.getByRole('heading', { name: 'Tôi thanh toán bằng thẻ được không?' })).toBeVisible()
  await study.getByLabel('Gõ đáp án bằng tiếng Anh').fill('can I pay by card')
  await study.getByRole('button', { name: 'Kiểm tra' }).click()
  await expect(study.getByText('Khớp với đáp án mẫu.')).toBeVisible()
  await study.getByRole('button', { name: 'Học lại' }).click()
  await expect(study.getByText(freshLabel(2), { exact: true })).toBeVisible()
})

test('personal cards support creation, duplicate detection, search, editing, and deletion', async ({
  page,
}) => {
  await page.setViewportSize({ width: 360, height: 800 })
  await page.goto('/#flashcard')
  const editor = page.getByRole('dialog')
  const study = page.getByRole('region', { name: 'Flashcard', exact: true })
  const add = page.getByRole('button', { name: 'Thêm thẻ', exact: true })
  const front = editor.getByLabel('Mặt trước · Tiếng Anh')
  const back = editor.getByLabel('Mặt sau · Tiếng Việt')
  const save = editor.getByRole('button', { name: 'Lưu thẻ' })

  await add.click()
  await front.fill('Give me a hand.')
  await back.fill('Giúp tôi một tay.')
  await editor.getByLabel('Ví dụ bằng tiếng Anh').fill('Can you give me a hand with this box?')
  await save.click()
  await expect(study.getByRole('heading', { name: 'Give me a hand.' })).toBeVisible()

  await add.click()
  await front.fill('give me a hand')
  await back.fill('Giúp tôi một tay.')
  await save.click()
  await expect(editor.getByRole('alert')).toHaveText('Thẻ này đã có trong bộ của bạn.')
  await editor.getByRole('button', { name: 'Đóng' }).click()

  const search = study.getByRole('searchbox', { name: 'Tìm thẻ' })
  await search.fill('giup toi')
  await expect(study.getByRole('heading', { name: 'Give me a hand.' })).toBeVisible()
  await search.fill('airport')
  await expect(study.getByText('Không tìm thấy thẻ phù hợp.')).toBeVisible()
  await search.clear()
  await study.getByRole('button', { name: 'Sửa thẻ: Give me a hand.' }).click()
  await front.fill('Could you give me a hand?')
  await save.click()

  await page.reload()
  await page.getByRole('button', { name: /Thẻ của tôi/ }).click()
  await study.getByRole('button', { name: 'Danh sách thẻ' }).click()
  await expect(study.getByRole('heading', { name: 'Could you give me a hand?' })).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  await study.getByRole('button', { name: 'Sửa thẻ: Could you give me a hand?' }).click()
  await editor.getByRole('button', { name: 'Xóa thẻ', exact: true }).click()
  await editor.getByRole('button', { name: 'Xác nhận xóa' }).click()
  await expect(study.getByText('Bạn chưa có thẻ nào.')).toBeVisible()
})

test('save a lesson, restore the deck and schedule with no duplicates', async ({ page }) => {
  await page.goto('/')
  await page.getByText('Tạo flashcard', { exact: true }).click()
  await page.getByText('Đã thêm vào Thẻ của tôi').waitFor()
  const nav = page.getByRole('navigation')
  await nav.getByRole('button', { name: 'Ôn tập', exact: true }).click()
  await nav.getByRole('button', { name: 'Flashcard', exact: true }).click()
  await page.getByRole('button', { name: /Thẻ của tôi/ }).click()
  const study = page.getByRole('region', { name: 'Flashcard', exact: true })
  await study.getByRole('button', { name: 'Lật xem đáp án' }).click()
  await study.getByRole('button', { name: 'Nhớ rồi' }).click()
  await page.locator('.fc-backup summary').click()
  const download = page.waitForEvent('download')
  await page.getByText('Tải bản sao lưu').click()
  const path = await (await download).path()
  await page.evaluate(() => localStorage.clear())
  await page.reload()
  await page.locator('.fc-backup summary').click()
  await page.getByLabel('Nhập bản sao lưu').setInputFiles(path)
  await expect(page.locator('.fc-backup')).toContainText('Đã thêm 1 thẻ và khôi phục 1 lịch ôn.')
  await expect(page.locator('.fc-list')).toContainText('Could I get an iced latte')
  await page.getByLabel('Nhập bản sao lưu').setInputFiles(path)
  await expect(page.locator('.fc-backup')).toContainText('Đã thêm 0 thẻ')
})

test('new, scheduled and due cards have distinct counts', async ({ page }) => {
  await page.goto('/#on-tap')
  await expect(page.locator('.shelfEntry')).toContainText(freshLabel())
  await page.evaluate(() => localStorage.setItem('speakly-flashcards', JSON.stringify({
    cards: [],
    schedule: {
      'starter-0-0': { days: 1, dueAt: 1 },
      'starter-0-7': { days: 1, dueAt: Date.now() + 86400000 },
    },
  })))
  await page.reload()
  await expect(page.locator('.shelfEntry')).toContainText(freshLabel(2) + ' · 1 thẻ đến hạn')
  await page.locator('.shelfEntry').click()
  await expect(page.locator('.fc-progress')).toContainText(freshLabel(2) + ' · 1 thẻ đến hạn')
})
