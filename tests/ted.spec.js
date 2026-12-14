import { expect, test } from '@playwright/test'

const tedUrl = 'https://www.youtube.com/watch?v=5MuIMqhT8DM&pp=ygUIdGVkIHRhbGs%3D'

test('the supplied TED link imports with timestamps and offers a fallback when embedding fails', async ({
  page,
}) => {
  await page.route('https://www.youtube.com/iframe_api', (route) =>
    route.fulfill({
      contentType: 'text/javascript',
      body: `
        let attempts = 0
        window.YT = { Player: class {
          constructor(node, options) {
            this.options = options
            const attempt = ++attempts
            window.playerVideoId = options.videoId
            setTimeout(() => {
              options.events.onReady({ target: this })
              if (attempt === 1) options.events.onError({ data: 101 })
            }, 0)
          }
          cueVideoById(segment) { window.playerSegment = segment }
          setPlaybackRate() {}
          destroy() {}
        }}
        window.onYouTubeIframeAPIReady()
      `,
    }),
  )

  await page.goto('/#nghe-chep')
  await page.getByRole('button', { name: 'YouTube', exact: true }).click()
  await page.getByLabel('Link YouTube').fill(tedUrl)
  await page.getByRole('button', { name: 'Nhập phụ đề', exact: true }).click()
  await page
    .getByLabel('Dán bản chép lời có mốc thời gian')
    .fill('0:30 First test line\n0:33 Second test line')
  await page.getByRole('button', { name: 'Dùng bản chép lời' }).click()

  const alert = page.locator('.youtube').getByRole('alert')
  await expect(alert).toContainText('Chủ video không cho phép phát trong ứng dụng khác.')
  await expect(page.getByRole('link', { name: /Mở YouTube/ })).toHaveAttribute(
    'href',
    'https://www.youtube.com/watch?v=5MuIMqhT8DM&t=30s',
  )
  await alert.getByRole('button', { name: 'Thử lại' }).click()
  await expect(page.getByRole('button', { name: 'Phát đoạn', exact: true })).toBeEnabled()
  expect(await page.evaluate(() => window.playerVideoId)).toBe('5MuIMqhT8DM')
  expect(await page.evaluate(() => window.playerSegment.startSeconds)).toBe(30)
})
