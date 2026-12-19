#!/usr/bin/env node
// Usage: node ios/scripts/capture-web-parity.cjs OUT [https://.../ or http://127.0.0.1:PORT/]
// Fresh empty context, Vietnamese, public static resources only. Render, don't replace the DOM.
const path = require('node:path')
const fs = require('node:fs/promises')
const { chromium } = require(process.env.SPEAKLY_PLAYWRIGHT || 'playwright')
const endpoint = new URL(process.argv[3] || 'https://speakly-redesign.vigilanthibiscus32.chatgpt.site/')
if (!(endpoint.hostname === 'speakly-redesign.vigilanthibiscus32.chatgpt.site' && endpoint.protocol === 'https:') &&
    !(endpoint.hostname === '127.0.0.1' && endpoint.protocol === 'http:')) throw Error('Expected reviewed public site or local public build')
const base = process.argv[2]
if (!base) throw Error('Pass an empty output directory')
const screens = [['today', 'Hôm nay'], ['library', 'Kho bài'], ['review', 'Ôn tập'], ['progress', 'Tiến độ'], ['advanced', 'Nâng cao']]
async function run() {
  await fs.mkdir(base, { recursive: true })
  if ((await fs.readdir(base)).length) throw Error('Output must be empty')
  const browser = await chromium.launch({
    ...(process.env.SPEAKLY_CHROMIUM ? {executablePath: process.env.SPEAKLY_CHROMIUM} : {}),
    ...(process.env.SPEAKLY_PROXY ? {proxy:{server:process.env.SPEAKLY_PROXY}} : {}),
  })
  const meta = { reference: endpoint.href, capturedUTC: new Date().toISOString(), engine:'Chromium ' + browser.version(),
    state:'anonymous, vi-VN, light, default text, fresh storage per viewport; no private API or provider requests',
    browserChrome:'content viewport only; no actual iOS system bars or hardware', results: [] }
  try {
    for (const [name,width,height] of [['compact',375,667],['standard',402,874],['large',440,956]]) {
      const dir = path.join(base,name)
      await fs.mkdir(dir)
      const context = await browser.newContext({viewport:{width,height},deviceScaleFactor:1,isMobile:true,hasTouch:true,
        serviceWorkers:'block',locale:'vi-VN',timezoneId:'Asia/Ho_Chi_Minh',colorScheme:'light',reducedMotion:'reduce'})
      try {
        await context.route('**/*', async route => {
          const url = new URL(route.request().url())
          if (url.origin !== endpoint.origin || !['GET','HEAD'].includes(route.request().method()) ||
              /^(?:\/__speakly(?:\/|$)|\/study(?:\/|$)|\/api(?:\/|$))/.test(url.pathname)) return route.abort()
          if (process.env.SPEAKLY_SYSTEM_FETCH === '1') {
            // Optional verified transport for a sandbox whose Chromium lacks the OS CA store.
            // Node still authenticates TLS normally; never ignore certificate errors.
            const res = await fetch(url, {method: route.request().method(), redirect:'manual'})
            const headers = Object.fromEntries(res.headers)
            delete headers['content-encoding']; delete headers['content-length']; delete headers['set-cookie']
            return route.fulfill({status:res.status,headers,body:Buffer.from(await res.arrayBuffer())})
          }
          return route.continue()
        })
        const page = await context.newPage()
        const response = await page.goto(endpoint.href,{waitUntil:'domcontentloaded'})
        if (!response?.ok()) throw Error('Reference page unavailable; do not substitute mock input.')
        const main = page.locator('main h1').first()
        await main.waitFor({state:'visible',timeout:45000})
        const build = await page.locator('script[type=module][src],link[rel=stylesheet][href]').evaluateAll(items =>
          items.map(el=>new URL(el.src || el.href).pathname).sort())
        const result = {name,width,height,build,screens:{}}
        for (const [screen,label] of screens) {
          const button = page.getByRole('button',{name:label,exact:true}).filter({visible:true}).first()
          await button.click()
          // Exactly one active group might be exposed by both desktop and mobile navs;
          // require one in the current viewport and at least one real heading.
          await page.waitForFunction(label=>[...document.querySelectorAll('button[aria-current]')].some(el=>
            el.textContent.trim()===label && el.getAttribute('aria-current')!=='false' && el.getBoundingClientRect().width>0),label)
          await main.waitFor({state:'visible'})
          if (screen === 'library') await page.getByPlaceholder(/Tìm lời Anh/).waitFor({state:'attached'})
          await page.locator('main [data-section-loading]').first().waitFor({state:'hidden'})
          await page.evaluate(async()=>{ await document.fonts.ready; window.scrollTo(0,0) })
          await page.screenshot({path:path.join(dir,screen+'.png'),animations:'disabled',fullPage:false})
          result.screens[screen] = {heading:await main.innerText()}
        }
        await page.getByRole('button',{name:'Hôm nay',exact:true}).filter({visible:true}).first().click()
        await page.getByRole('button',{name:/Trợ lý ảo/}).filter({visible:true}).first().click()
        const dialog = page.getByRole('region',{name:'Trợ lý Speakly'})
        await dialog.waitFor()
        await page.evaluate(()=>document.fonts.ready)
        await page.screenshot({path:path.join(dir,'assistant.png'),animations:'disabled',fullPage:false})
        result.screens.assistant = {surface:'open assistant, no typed or real conversation'}
        meta.results.push(result)
      } finally { await context.close() }
    }
  } finally {
    await browser.close()
    await fs.writeFile(path.join(base,'reference.json'),JSON.stringify(meta,null,2)+'\n')
  }
}
run().catch(e=>{console.error(e.message);process.exitCode=1})
