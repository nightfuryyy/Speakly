import { expect, test } from '@playwright/test'
import { gistClips, microClips } from '../src/advanced-listening-data.js'

const button = (scope, name) => scope.getByRole('button', { name, exact: true })

async function open(page, kind, lang = 'vi') {
  if (lang === 'en') await page.addInitScript(() => localStorage.setItem('speakly-ui-language', 'en'))
  await page.goto('/#nang-cao')
  await page.locator('[data-advanced-drill="' + kind + '"]').click()
  const panel = page.locator('.advancedListening')
  await expect(panel).toBeVisible()
  return panel
}

// Keep completion, cancellation, playback failure and stale events independently controllable.
async function controlledAudio(page) {
  await page.addInitScript(() => {
    window.clips = []
    window.Audio = class {
      constructor(url) { this.url = url }
      play() { window.clips.push(this); return Promise.resolve() }
      pause() { this.stopped = true }
    }
  })
}
async function finish(page) {
  await page.evaluate(() => window.clips.at(-1).onended())
}

test('bundled recordings decode; a real micro clip plays to completion on mobile', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 660 })
  const panel = await open(page, 'micro-dictation')
  const bank = [...microClips, ...gistClips]
  const durations = await page.evaluate(async urls => {
    const context = new OfflineAudioContext(1, 100, 24000)
    return Promise.all(urls.map(async url => {
      const response = await fetch(url)
      return (await context.decodeAudioData(await response.arrayBuffer())).duration
    }))
  }, bank.map(c => c.url))
  durations.forEach((duration, i) => {
    expect(Math.abs(duration - bank[i].duration)).toBeLessThan(.12)
    if (i < microClips.length) {
      expect(duration).toBeGreaterThanOrEqual(5)
      expect(duration).toBeLessThanOrEqual(10)
    }
  })
  await expect(panel.getByRole('textbox')).toHaveCount(0)
  await expect(panel).not.toContainText(microClips[0].text)
  await button(panel, 'Nghe đoạn này').click()
  await expect(panel.getByRole('textbox')).toBeVisible({ timeout: 10500 })
  await expect(panel).not.toContainText(microClips[0].text)
  await panel.getByRole('textbox').fill(microClips[0].text.toUpperCase().replace('.', ''))
  await button(panel, 'Đối chiếu').click()
  await expect(panel).toContainText('Từ đúng: 16/16')
  await expect(panel).toContainText(microClips[0].text)
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
})

test('dictation diagnoses are learner-selected, stay through blind replay and clear on new clip', async ({ page }) => {
  await controlledAudio(page)
  await page.setViewportSize({ width: 320, height: 640 })
  const panel = await open(page, 'micro-dictation')
  await button(panel, 'Nghe đoạn này').click()
  await finish(page)
  await panel.getByRole('textbox').fill(microClips[0].text.replace('short agenda ', '').replace('people', 'colleagues') + ' now')
  await button(panel, 'Đối chiếu').click()
  await expect(panel).toContainText('Thiếu: short agenda')
  await expect(panel.locator('.alTranscript mark')).toHaveText(['short', 'agenda', 'people'])
  await expect(panel.locator('.alTranscript')).toHaveText(microClips[0].text)
  await expect(panel).toContainText('Thừa: 1')
  const reasons = panel.getByRole('combobox', { name: /^Lý do/ })
  await expect(reasons).toHaveCount(3)
  for (const [i, cause] of ['sound', 'meaning', 'spelling'].entries()) {
    await expect(reasons.nth(i)).toHaveValue('')
    await reasons.nth(i).selectOption(cause)
  }
  await expect(panel.getByRole('status')).toHaveCount(3)
  await button(panel, 'Nghe lại không nhìn chữ').click()
  await expect(panel.locator('.alTranscript')).toBeHidden()
  await expect(panel.getByText('colleagues', { exact: true })).toBeHidden()
  await expect(reasons).toHaveCount(0)
  await finish(page)
  await button(panel, 'Xem lại kết quả').click()
  await expect(reasons.first()).toHaveValue('sound')
  await button(panel, 'Thử đoạn mới').click()
  await expect(button(panel, 'Nghe đoạn này')).toBeFocused()
  await expect(panel).not.toContainText(microClips[0].text)
  await button(panel, 'Nghe đoạn này').click()
  expect(await page.evaluate(() => window.clips.map(a => a.url))).toEqual([microClips[0].url, microClips[0].url, microClips[1].url])
  await finish(page)
  await button(panel, 'Chưa nghe ra, xem lời').click()
  await expect(panel).toContainText(microClips[1].text)
  await button(panel, 'Chép lại').click()
  await expect(panel).not.toContainText(microClips[1].text)
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
})

test('gist before detail requires a separate listen, assisted review and a fresh transfer clip', async ({ page }) => {
  await controlledAudio(page)
  await page.setViewportSize({ width: 375, height: 740 })
  const panel = await open(page, 'gist-detail', 'en')
  const story = gistClips[0]
  const [gist, detail] = story.questions
  await expect(panel).not.toContainText(story.text)
  await expect(panel).not.toContainText(detail.prompt.en)
  await button(panel, 'Play clip').click()
  await expect(button(panel, gist.choices[0].en)).toHaveCount(0)
  await finish(page)
  await button(panel, gist.choices[0].en).click()
  await expect(panel).not.toContainText('Not quite')
  await expect(panel).toContainText(detail.prompt.en)
  await expect(button(panel, detail.choices[detail.answer].en)).toHaveCount(0)
  await button(panel, 'Replay').click()
  await finish(page)
  await button(panel, 'Show transcript').click()
  await expect(panel).toContainText(story.text)
  await button(panel, 'Hide transcript').click()
  await button(panel, detail.choices[detail.answer].en).click()
  await expect(panel).toContainText('You used the transcript')
  await expect(panel).toContainText('Main idea · Not quite')
  await expect(panel).toContainText('Detail · Correct')
  await expect(panel).toContainText(detail.evidence)
  await button(panel, 'Replay without text').click()
  await expect(panel.getByText('Main idea · Not quite')).toBeHidden()
  await finish(page)
  await button(panel, 'Try a new clip').click()
  await expect(panel).not.toContainText(detail.evidence)
  await expect(panel).not.toContainText(gistClips[1].text)
  await button(panel, 'Play clip').click()
  expect(await page.evaluate(() => window.clips.map(a => a.url))).toEqual([story.url, story.url, story.url, gistClips[1].url])
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
})

test('stopped, failed, skipped and stale audio never unlock a different drill', async ({ page }) => {
  await controlledAudio(page)
  const panel = await open(page, 'micro-dictation', 'en')
  await button(panel, 'Play clip').click()
  await button(panel, 'Stop').click()
  await finish(page)
  await expect(panel.getByRole('textbox')).toHaveCount(0)
  await button(panel, 'Play clip').click()
  await page.evaluate(() => window.clips.at(-1).onerror())
  await expect(panel.getByRole('alert')).toContainText('Audio unavailable')
  await button(panel, 'Retry audio').click()
  await button(panel, 'Skip clip').click()
  await finish(page)
  await expect(panel.getByRole('textbox')).toHaveCount(0)
  await expect(panel.getByRole('alert')).toHaveCount(0)
  await button(panel, 'Play clip').click()
  await page.locator('.advancedBack').click()
  expect(await page.evaluate(() => window.clips.at(-1).stopped)).toBe(true)
  await page.locator('[data-advanced-drill="gist-detail"]').click()
  await finish(page)
  await expect(panel).not.toContainText(gistClips[0].questions[0].choices[0].en)
})

test('unassisted listening works on every story; only an explicit restart repeats the first one', async ({ page }) => {
  await controlledAudio(page)
  const panel = await open(page, 'gist-detail')
  for (const [index, story] of gistClips.entries()) {
    await expect(panel).not.toContainText(story.text)
    for (const [stage, question] of story.questions.entries()) {
      await button(panel, stage ? 'Nghe lại' : 'Nghe đoạn này').click()
      expect(await page.evaluate(() => window.clips.at(-1).url)).toBe(story.url)
      await finish(page)
      await button(panel, question.choices[question.answer].vi).click()
    }
    await expect(panel).toContainText('Ý chính · Đúng')
    await expect(panel).toContainText('Chi tiết · Đúng')
    await expect(panel).not.toContainText('Bạn đã mở xem lời bài nghe')
    await expect(panel).not.toContainText(story.text)
    await button(panel, 'Xem lời bài nghe').click()
    await expect(panel).toContainText(story.text)
    await button(panel, index === gistClips.length - 1 ? 'Luyện lại từ đầu' : 'Thử đoạn mới').click()
  }
  await expect(panel).toContainText('Đoạn 1/' + gistClips.length)
  await expect(panel).not.toContainText('Ý chính · Đúng')
})
