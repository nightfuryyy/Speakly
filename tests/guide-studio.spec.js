import { test, expect } from '@playwright/test'

const send = async (page, question) => {
  await page.getByLabel('Hỏi trợ lý').fill(question)
  await page.getByRole('button', { name: 'Gửi câu hỏi' }).click()
}
const openGuide = page => page.getByRole('button', { name: /^Trợ lý(?: ảo)? Speakly$/ }).click()
const draft = page => page.getByRole('button', { name: 'Mở bản nháp bài luyện' })
const studio = page => page.getByRole('dialog', { name: 'Tạo bài luyện với AI' })

test('Guide prepares a topic exercise, then only the Studio Generate click calls Gemini', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 720 })
  const requests = []
  await page.route('https://generativelanguage.googleapis.com/**', route => {
    requests.push(route.request().postDataJSON())
    const lesson = { title: 'Animals', titleVi: 'Động vật', payload: { items: [
      { term: 'fox', meaningVi: 'con cáo', sentence: 'A fox ran across the road.', sentenceVi: 'Một con cáo chạy ngang đường.' },
      { term: 'rabbit', meaningVi: 'con thỏ', sentence: 'The rabbit lives in a field.', sentenceVi: 'Con thỏ sống trên đồng.' },
    ] } }
    return route.fulfill({ json: { candidates: [{ content: { parts: [{ text: JSON.stringify(lesson) }] } }] } })
  })
  await page.goto('/')
  await openGuide(page)
  await send(page, 'Làm sao tạo bài tập về động vật?')
  await expect(page.locator('.guideLine.assistant').last()).toContainText('Mở Tạo bài luyện với AI')
  await expect(draft(page)).toHaveCount(0)
  await send(page, 'Tạo một bài học về động vật, 2 mục, A2')
  await draft(page).click()
  await expect(studio(page).getByLabel('Dạng bài')).toHaveValue('topic')
  await expect(studio(page).getByLabel('Trình độ CEFR')).toHaveValue('A2')
  await expect(studio(page).getByLabel('Số mục (1–50)')).toHaveValue('2')
  await expect(studio(page).getByLabel('Bạn muốn luyện chủ đề nào?')).toHaveValue(/động vật/)
  expect(requests).toHaveLength(0)
  await studio(page).getByRole('button', { name: 'Cài đặt AI để tạo bài' }).click()
  const ai = page.getByRole('dialog', { name: 'Cài đặt AI' })
  await ai.locator('#key').fill('AQ.MockNoNetwork')
  await ai.getByRole('checkbox', { name: /Free Tier/ }).check()
  await ai.getByRole('button', { name: 'Lưu cài đặt' }).click()
  expect(requests).toHaveLength(0)
  await studio(page).getByRole('button', { name: 'Tạo bài', exact: true }).click()
  await expect(studio(page).getByRole('heading', { name: 'Động vật' })).toBeVisible()
  expect(requests).toHaveLength(1)
})

test('Guide opens the existing dialogue builder with the prepared description, CEFR and turns', async ({ page }) => {
  await page.goto('/')
  await openGuide(page)
  await send(page, 'Tạo hội thoại 3 lượt về đổi ca làm, B2')
  await draft(page).click()
  const form = page.locator('.dialogueStudio')
  await expect(form.getByRole('textbox')).toHaveValue(/đổi ca/)
  await expect(form.getByLabel('Trình độ')).toHaveValue('B2')
  await expect(form.getByLabel('Số lượt')).toHaveValue('3')
})

test('the offline Guide answers the short current-step question instead of staying busy', async ({ page }) => {
  await page.goto('/')
  await openGuide(page)
  await send(page, 'Tôi nên làm gì tiếp?')
  await expect(page.locator('.guideLog .assistant').last()).toContainText('Sổ tay trên máy')
  await expect(page.locator('.guideLog')).not.toContainText('Đang trả lời')
  await page.getByLabel('Hỏi trợ lý').fill('Một câu khác')
  await expect(page.getByRole('button', { name: 'Gửi câu hỏi' })).toBeEnabled()
})

test('opening another chat draft while Studio is open replaces all draft fields', async ({ page }) => {
  await page.goto('/')
  await openGuide(page)
  await send(page, 'Tạo bài đọc hiểu về du lịch A1')
  await draft(page).click()
  const panel = studio(page)
  await expect(panel.getByLabel('Dạng bài')).toHaveValue('reading')
  await expect(panel.getByLabel('Trình độ CEFR')).toHaveValue('A1')
  await panel.getByRole('button', { name: /^Trợ lý(?: ảo)? Speakly$/ }).click()
  await send(page, 'Tạo 20 câu thành ngữ về công việc B2')
  await panel.getByRole('button', { name: 'Mở bản nháp bài luyện' }).last().click()
  await expect(panel.getByLabel('Dạng bài')).toHaveValue('topic')
  await expect(panel.getByLabel('Trình độ CEFR')).toHaveValue('B2')
  await expect(panel.getByLabel('Số mục (1–50)')).toHaveValue('20')
  await expect(panel.getByLabel('Bạn muốn luyện chủ đề nào?')).toHaveValue(/công việc/)
})

test('the Guide answers backup and saved-lesson questions without offering a draft', async ({ page }) => {
  await page.goto('/')
  await openGuide(page)
  await send(page, 'Cho tôi biết cách sao lưu flashcard')
  await expect(page.locator('.guideLine.assistant').last()).toContainText('Tải bản sao lưu')
  await send(page, 'Cho mình xem danh sách bài học đã lưu')
  await expect(page.locator('.guideLine.assistant').last()).toContainText('Bài của tôi')
  await expect(draft(page)).toHaveCount(0)
  await send(page, 'Cho mình 5 câu trắc nghiệm về thì quá khứ')
  await expect(draft(page)).toHaveCount(1)
})
