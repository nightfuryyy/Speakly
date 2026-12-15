import { expect, test } from '@playwright/test'
import { existsSync } from 'node:fs'
import { wav } from '../src/audio.js'
import { assetDirectory } from '../src/pronunciation-assets.js'

const action = 'Kiểm tra phát âm trên máy'
const matchingAudio = new URL('../public/audio/reading/0-0.mp3', import.meta.url).pathname
const prepared = existsSync(new URL('../public/' + assetDirectory + 'pronunciada-en.bin.0', import.meta.url))

async function saveData(page) {
  await page.addInitScript(() => Object.defineProperty(navigator, 'connection', { value: { saveData: true } }))
}

test('Speaking and IPA do not start Pronunciada', async ({ page }) => {
  const requests = []
  page.on('request', r => requests.push(r.url()))
  await page.goto('/')
  await page.getByRole('button', { name: 'Luyện phát âm IPA' }).click()
  await expect(page.getByRole('dialog', { name: 'Luyện phát âm IPA' })).toBeVisible()
  await page.waitForLoadState('networkidle')
  expect(requests.filter(url => /pronunciation-client|pronunciation.worker|\/pronunciation\/|\.wasm/.test(url))).toEqual([])
})

test('Save-Data leaves the fixed-sentence check manual, custom passages never offer it', async ({ page }) => {
  await saveData(page)
  const requests = []
  page.on('request', r => requests.push(r.url()))
  await page.goto('/#luyen-doc')
  await expect(page.getByText('Chọn một câu có sẵn trong bài đọc để dùng tính năng này.')).toBeVisible()
  await expect(page.locator('.pronunciationPanel')).toContainText('Pronunciada sẽ tải khi bạn bấm kiểm tra')
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await expect(page.getByText('Ghi âm hoặc chọn tệp âm thanh ở trên trước khi kiểm tra.')).toBeVisible()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await expect(page.getByRole('button', { name: action })).toBeEnabled()
  expect(requests.filter(url => /\/pronunciation\/|\.wasm/.test(url))).toEqual([])
  await page.getByLabel('Văn bản riêng').fill('My custom sentence.')
  await page.getByRole('button', { name: 'Dùng đoạn này', exact: true }).click()
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await expect(page.getByRole('button', { name: action })).toHaveCount(0)
  await expect(page.locator('.pronunciationPanel')).not.toContainText('Pronunciada')
})

test('real WASM scoring of built-in sample on a narrow screen stays local', async ({ page }) => {
  test.skip(!prepared, 'Run npm run pronunciation:assets to prepare verified on-device model assets')
  test.setTimeout(120_000)
  await page.setViewportSize({ width: 375, height: 812 })
  await page.addInitScript(() => {
    window.stages = []
    window.Worker = class extends Worker {
      constructor(...args) {
        super(...args)
        this.addEventListener('message', ({ data }) => {
          if (data?.progress) window.stages.push(data.progress)
        })
      }
    }
  })
  const requests = []
  page.on('request', r => requests.push([r.method(), r.url()]))
  await page.goto('/#luyen-doc')
  await expect(page.locator('.pronunciationPanel')).toContainText('Đã tải xong Pronunciada.', { timeout: 90_000 })
  expect(await page.evaluate(() => window.scrollY)).toBe(0)
  expect(await page.evaluate(() => window.stages.at(-1).stage)).toBe('engine')
  const origin = new URL(page.url()).origin
  await page.route('**/*', route =>
    route.request().method() === 'GET' && route.request().url().startsWith(origin + '/')
      ? route.continue() : route.abort())
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await page.getByRole('button', { name: action }).click()
  await expect(page.getByRole('button', { name: 'Nghe câu mẫu' })).toBeVisible({ timeout: 100_000 })
  await expect(page.locator('.pronunciationSounds').first()).toContainText('/ɪ/')
  const sentence = page.locator('.pronunciationSentence button span:first-child')
  expect((await sentence.allTextContents()).join(' ')).toBe('It was raining when I left home, so I stopped at a bakery near the bus stop.')
  const cold = await page.evaluate(() => window.stages)
  expect(cold.some(p => p.stage === 'model' && p.downloading && p.loaded > 0 && p.loaded < p.total)).toBe(true)
  expect(cold.slice(-2).map(p => p.stage)).toEqual(['engine', 'scoring'])

  // A second check can reuse the live worker without showing another download.
  await page.getByRole('button', { name: 'Kiểm tra lại', exact: true }).click()
  await expect(page.locator('.pronunciationSounds')).toBeVisible({ timeout: 30_000 })
  expect(await page.evaluate(n => window.stages.slice(n).map(p => p.stage), cold.length)).toEqual(['scoring'])

  // Reload to release the worker while retaining Cache Storage.
  await page.reload()
  await expect(page.locator('.pronunciationPanel')).toContainText('Đã tải xong Pronunciada.', { timeout: 45_000 })
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await page.getByRole('button', { name: action }).click()
  await expect(page.locator('.pronunciationSounds')).toBeVisible({ timeout: 60_000 })
  const warm = await page.evaluate(() => window.stages.filter(p => p.stage === 'model'))
  expect(warm.at(-1).cached).toBe(warm.at(-1).total)
  expect(warm.every(p => !p.downloading && p.loaded === p.cached)).toBe(true)
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(375)
  expect(requests.some(([method, url]) => method !== 'GET' || !url.startsWith(origin + '/'))).toBe(false)
  expect(requests.filter(([, url]) => url.includes(assetDirectory))).toHaveLength(4)
})

test('wrong-passage audio is withheld by the real model', async ({ page }) => {
  test.skip(!prepared, 'Requires the verified local model files')
  test.setTimeout(120_000)
  await page.goto('/#luyen-doc')
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  const wrongAudio = new URL('../public/audio/reading/3-1.mp3', import.meta.url).pathname
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(wrongAudio)
  await page.getByRole('button', { name: action }).click()
  await expect(page.getByText(/Chưa chấm được/)).toBeVisible({ timeout: 100_000 })
  await expect(page.locator('.pronunciationSentence, .pronunciationSounds')).toHaveCount(0)
})

test('in-flight warmup survives sentence switches and is reused on explicit check', async ({ page }) => {
  await page.addInitScript(() => {
    window.messages = []
    const Native = window.Worker
    window.Worker = class {
      constructor(url, options) {
        if (!String(url).includes('pronunciation.worker')) return new Native(url, options)
      }
      postMessage({ id, warmup, samples, target }) {
        window.messages.push([!!warmup, !!samples, !!target, document.readyState])
        const send = data => this.onmessage({ data: { id, ...data } })
        if (warmup) {
          window.finishWarmup = () => send({ ready: true })
          send({ progress: { stage: 'model', loaded: 3e6, total: 12e6, cached: 1e6, downloading: true } })
        } else send({ words: null })
      }
      terminate() {}
    }
  })
  await page.goto('/#luyen-doc')
  const panel = page.locator('.pronunciationPanel')
  const bar = panel.getByRole('progressbar')
  await expect(bar).toHaveAttribute('aria-valuetext', '25%')
  expect(await page.evaluate(() => window.scrollY)).toBe(0)
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await expect(bar).toHaveAttribute('aria-valuetext', '25%')
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await panel.getByRole('button', { name: action }).click()
  await expect(panel.getByRole('button', { name: 'Hủy kiểm tra' })).toBeVisible()
  await expect(bar).toHaveAttribute('aria-valuetext', '25%')
  expect(await page.evaluate(() => window.messages)).toEqual([[true, false, false, 'complete']])
  await page.evaluate(() => window.finishWarmup())
  await expect(panel).toContainText('Chưa chấm được')
  expect(await page.evaluate(() => window.messages)).toEqual([
    [true, false, false, 'complete'], [false, true, true, 'complete'],
  ])
})

async function openFixture(page, language = 'vi') {
  await saveData(page)
  await page.addInitScript(language => {
    localStorage.setItem('speakly-ui-language', language)
    const NativeWorker = window.Worker
    window.Worker = class {
      constructor(url, options) {
        if (!String(url).includes('pronunciation.worker')) return new NativeWorker(url, options)
      }
      postMessage({ id, warmup, target }) {
        if (warmup) return this.onmessage({ data: { id, ready: true } })
        const words = target.words.map((w, i) => ({
          text: w.text,
          status: i === 7 ? 'unclear' : 'matched',
          phones: w.syllables.flatMap(s => s.phones).map((p, j) => ({
            ipa: p.ipa, status: (i === 2 && j === 1) || (i === 9 && j === 4) ? 'practice' : 'matched',
          })),
        }))
        window.advance = progress => this.onmessage({ data: progress ? { id, progress } : { id, words } })
        window.advance({ stage: 'model', loaded: 10e6, total: 40e6, cached: 5e6, downloading: true })
      }
      terminate() { window.terminated = true }
    }
  }, language)
  await page.goto('/#luyen-doc')
  await page.getByRole('button', { name: language === 'vi' ? 'Từng câu' : 'By sentence', exact: true }).click()
  await page.getByLabel(language === 'vi' ? 'Dùng tệp ghi âm' : 'Use an audio file').setInputFiles(matchingAudio)
  const panel = page.locator('.pronunciationPanel')
  await panel.locator('.primary').click()
  await expect(panel.getByRole('progressbar')).toHaveAttribute('aria-valuetext', '25%')
  return panel
}

test('mobile feedback locates a middle and final sound even on matched words, with replay', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 812 })
  const panel = await openFixture(page)
  await page.evaluate(() => window.advance())
  await expect(panel).toContainText('2 từ cần luyện')
  await expect(panel.locator('.pronunciationWord h5')).toHaveText('raining')
  await expect(panel.locator('.pronunciationCue')).toContainText('Âm thứ 2 /eɪ/')
  await panel.getByRole('button', { name: /Từ cần luyện tiếp/ }).click()
  await expect(panel.locator('.pronunciationWord h5')).toHaveText('stopped')
  await expect(panel.locator('.pronunciationCue')).toContainText('Âm cuối /t/')
  await expect(panel.locator('.pronunciationSounds button[data-tone="practice"]')).toHaveCount(1)
  await panel.getByRole('button', { name: 'Âm đầu /s/ · Khớp mẫu' }).press('Enter')
  await expect(panel.locator('.pronunciationCue')).toContainText('Âm đầu /s/')
  await panel.getByRole('button', { name: /^so ·/ }).click()
  await expect(panel.locator('.pronunciationCue')).toContainText('Chưa nghe đủ rõ')
  await expect(panel.locator('.pronunciationSounds button[data-tone="practice"]')).toHaveCount(0)
  await panel.getByRole('button', { name: /^the ·/ }).click()
  const word = page.waitForRequest('**/audio/words/the.mp3')
  await panel.getByRole('button', { name: 'Nghe từ' }).click()
  await word
  await panel.getByRole('button', { name: 'Nghe bản thu' }).click()
  await expect(panel.getByRole('button', { name: 'Dừng phát' })).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(375)
  await page.getByRole('button', { name: 'Câu tiếp' }).click()
  await expect(panel.locator('.pronunciationFeedback')).toHaveCount(0)
})

test('download, cache and unknown-size stages remain distinct in English at 320px', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 760 })
  const panel = await openFixture(page, 'en')
  await expect(panel).toContainText('10 / 40 MB · 5 MB from cache')
  const bar = panel.getByRole('progressbar')
  await bar.evaluate(el => el.scrollIntoView({ block: 'end' }))
  const progress = await bar.boundingBox()
  expect(progress.y + progress.height).toBeLessThanOrEqual((await page.locator('.primaryNav').boundingBox()).y)
  await page.evaluate(() => window.advance({ stage: 'model', loaded: 30e6, total: 40e6, cached: 5e6, downloading: true }))
  await expect(panel.getByRole('progressbar')).toHaveAttribute('aria-valuetext', '75%')
  for (const stage of ['engine', 'scoring']) {
    await page.evaluate(stage => window.advance({ stage }), stage)
    await expect(panel.getByRole('progressbar')).not.toHaveAttribute('value')
    await expect(panel).not.toContainText('%')
  }
  await page.evaluate(() => window.advance())
  await panel.getByRole('button', { name: /^stopped ·/ }).click()
  await expect(panel.locator('.pronunciationCue')).toContainText('Final sound /t/')
  await expect(panel).toContainText('2 words to practise')
  const own = panel.getByRole('button', { name: 'My recording' })
  await own.evaluate(el => el.scrollIntoView({ block: 'end' }))
  await own.click({ trial: true })
  const area = await own.boundingBox()
  expect(area.y + area.height).toBeLessThanOrEqual((await page.locator('.primaryNav').boundingBox()).y)
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320)
})

test('cancel, stale completion and a stalled retry preserve the recording', async ({ page }) => {
  await page.clock.install()
  const panel = await openFixture(page)
  await panel.getByRole('button', { name: 'Hủy kiểm tra' }).click()
  expect(await page.evaluate(() => window.terminated)).toBe(true)
  await page.evaluate(() => window.advance())
  await expect(panel).toContainText('Đã hủy kiểm tra')
  await expect(panel.locator('.pronunciationFeedback, progress')).toHaveCount(0)
  await panel.getByRole('button', { name: action }).click()
  await expect(panel.getByRole('progressbar')).toHaveAttribute('aria-valuetext', '25%')
  await page.clock.fastForward(121_000)
  await expect(panel).toContainText('Quá trình kiểm tra bị gián đoạn')
  await expect(panel.getByRole('button', { name: action })).toBeEnabled()
})

test('silent file and blocked download never yield fabricated word warnings', async ({ page }) => {
  await saveData(page)
  const requests = []
  await page.route('**/pronunciation/**', route => {
    requests.push(route.request().url())
    return route.abort()
  })
  await page.goto('/#luyen-doc')
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  const silence = wav([new Float32Array(16000)], 16000)
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles({
    name: 'silence.wav', mimeType: 'audio/wav', buffer: Buffer.from(await silence.arrayBuffer()),
  })
  await expect(page.getByText(/không có tín hiệu âm thanh/)).toBeVisible()
  expect(requests).toEqual([])
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  await page.getByRole('button', { name: action }).click()
  await expect(page.getByText(/Chưa tải hoặc chạy được/)).toBeVisible()
  expect(requests.length).toBeGreaterThan(0)
  await expect(page.getByRole('button', { name: action })).toBeEnabled()
  await expect(page.locator('.pronunciationFeedback, .pronunciationProgress')).toHaveCount(0)
})

test('a stalled lazy import times out before the worker starts and ignores late completion', async ({ page }) => {
  await saveData(page)
  await page.clock.install()
  let stalled
  const modelRequests = []
  await page.route(/\/pronunciation-client(?:-[\w-]+)?\.js(?:\?.*)?$/, route => { stalled = route })
  page.on('request', req => { if (req.url().includes(assetDirectory)) modelRequests.push(req.url()) })
  await page.goto('/#luyen-doc')
  await page.getByRole('button', { name: 'Từng câu', exact: true }).click()
  await page.getByLabel('Dùng tệp ghi âm').setInputFiles(matchingAudio)
  const panel = page.locator('.pronunciationPanel')
  await panel.getByRole('button', { name: action }).click()
  await expect.poll(() => !!stalled).toBe(true)
  await expect(panel.getByRole('button', { name: 'Hủy kiểm tra' })).toBeEnabled()
  await page.clock.fastForward(121_000)
  await expect(panel).toContainText('Quá trình kiểm tra bị gián đoạn')
  await stalled.continue()
  await page.waitForLoadState('networkidle')
  expect(modelRequests).toEqual([])
  await expect(panel.getByRole('button', { name: action })).toBeEnabled()
})
