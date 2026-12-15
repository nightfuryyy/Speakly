import { test, expect } from '@playwright/test'
import { interviewTracks } from '../src/interviewBank'

const gemini = 'https://generativelanguage.googleapis.com/**'
const reply = (route, value) =>
  route.fulfill({
    json: {
      candidates: [{ content: { parts: [{ text: JSON.stringify(value) }] } }],
    },
  })
const button = (page, name) => page.getByRole('button', { name, exact: true })

async function configureGemini(page) {
  await button(page, 'Cài đặt AI').click()
  await page.locator('#key').fill('AQ.mockKeyOnly')
  await page.getByRole('dialog').getByRole('checkbox', { name: /Free Tier/ }).check()
  await button(page, 'Lưu cài đặt').click()
}

test('interview context shapes the full Gemini question set and coaching on explicit request', async ({
  page,
}) => {
  const prompts = []
  const questions = [
    {
      en: 'How does accounting prepare you for product analysis?',
      vi: 'Kế toán giúp bạn chuẩn bị cho công việc phân tích sản phẩm ra sao?',
      tip: 'Liên hệ một kỹ năng có thể chuyển sang vai trò mới.',
    },
    {
      en: 'How would you measure whether an onboarding change worked?',
      vi: 'Bạn sẽ đo hiệu quả của thay đổi trong quá trình giới thiệu sản phẩm thế nào?',
      tip: 'Chọn một chỉ số gắn với giá trị cho khách hàng.',
    },
    {
      en: 'How would you explain a confusing metric to a colleague?',
      vi: 'Bạn sẽ giải thích một chỉ số khó hiểu cho đồng nghiệp thế nào?',
      tip: 'Đưa ra một ví dụ đơn giản.',
    },
  ]
  await page.route(gemini, (route) => {
    const prompt = route.request().postDataJSON().contents[0].parts[0].text
    prompts.push(prompt)
    if (prompt.startsWith('Create a practice interview')) return reply(route, { questions })
    return reply(route, {
      usage: 'Dùng từ cụ thể hơn.',
      reply: 'What did you learn from that comparison?',
    })
  })
  await page.goto('/#phong-van')
  await configureGemini(page)
  const first = page.locator('.interview h3')
  await page.getByLabel('Lưu hồ sơ phỏng vấn trên thiết bị này').check()
  await page.getByLabel('Công việc hiện tại').fill('Kế toán kho')
  await page.getByLabel('Vị trí ứng tuyển').fill('Product Analyst')
  await page.getByLabel('Bạn muốn phỏng vấn như thế nào?').fill('Vòng HR, tập trung vào chuyển ngành')
  await page.getByText('Cá nhân hóa với AI', { exact: true }).click()
  await page.getByLabel('Yêu cầu công việc (JD)').fill('SQL và đo chỉ số onboarding')
  await page.getByLabel('Kinh nghiệm').selectOption('Có kinh nghiệm')
  await expect(first).toHaveText(interviewTracks[0].questions[0].en)
  expect(prompts).toHaveLength(0)

  await button(page, 'Tạo câu hỏi với Gemini').click()
  await expect(first).toHaveText(questions[0].en)
  await page.getByText('Dịch & gợi ý', { exact: true }).click()
  await expect(page.getByText(questions[0].vi)).toBeVisible()
  await expect(page.getByText(questions[0].tip)).toBeVisible()
  await button(page, 'Nhập câu trả lời').click()
  await page.locator('.answer textarea').fill('I compared daily receipts with inventory reports.')
  await button(page, 'Nhận xét với Gemini').click()
  await button(page, 'Luyện câu hỏi tiếp nối').click()
  await expect(first).toHaveText('What did you learn from that comparison?')
  await button(page, 'Bỏ qua').click()
  await expect(first).toHaveText(questions[1].en)
  await button(page, 'Bỏ qua').click()
  await expect(first).toHaveText(questions[2].en)
  expect(prompts).toHaveLength(2)
  for (const prompt of prompts) {
    for (const value of [
      'Kế toán kho',
      'Product Analyst',
      'Vòng HR, tập trung vào chuyển ngành',
      'SQL và đo chỉ số onboarding',
      'Có kinh nghiệm',
    ]) {
      expect(prompt).toContain(value)
    }
  }
  expect(prompts[1]).toContain('I compared daily receipts with inventory reports.')
  expect(prompts[1]).toContain(questions[0].en)
  await page.reload()
  await expect(page.getByLabel('Công việc hiện tại')).toHaveValue('Kế toán kho')
  await expect(first).toHaveText(interviewTracks[0].questions[0].en)
})

test('malformed or unapplied interview generation leaves stock practice available', async ({ page }) => {
  let callCount = 0
  await page.route(gemini, (route) => {
    callCount++
    const questions = callCount === 1 ? [] : interviewTracks[1].questions.slice(0, 3)
    return reply(route, { questions })
  })
  await page.goto('/#phong-van')
  await configureGemini(page)
  const context = page.getByLabel('Công việc hiện tại')
  const question = page.locator('.interview h3')
  const generate = button(page, 'Tạo câu hỏi với Gemini')
  await expect(generate).toBeDisabled()
  await context.fill('Lập trình ứng dụng')
  await generate.click()
  await expect(page.getByRole('alert')).toContainText('bộ câu hỏi chưa phù hợp')
  await expect(question).toHaveText(interviewTracks[0].questions[0].en)
  await expect(context).toHaveValue('Lập trình ứng dụng')
  await generate.click()
  await expect(question).toHaveText(interviewTracks[1].questions[0].en)
  await context.fill('Kỹ sư hỗ trợ')
  await expect(question).toHaveText(interviewTracks[0].questions[0].en)
  expect(callCount).toBe(2)
  await button(page, 'Bỏ qua').click()
  await expect(question).toHaveText(interviewTracks[0].questions[1].en)
})
