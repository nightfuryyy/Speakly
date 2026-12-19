import {test,expect} from '@playwright/test'

test('small-screen Studio creates reading comprehension, grades and reopens saved exercise',async({page})=>{
 const origin='http://127.0.0.1:4184'
 const calls=[]
 await page.setViewportSize({width:320,height:700})
 await page.route(origin+'/**',async route=>{
  const {pathname,search}=new URL(route.request().url())
  if (pathname==='/__speakly/config') return route.fulfill({json:{gemini:1,groq:1,geminiRender:true}})
  if (pathname==='/__speakly/provider'){
   const call=route.request().postDataJSON();calls.push(call)
   const data={title:'At the store',titleVi:'Tại cửa hàng',payload:{
    passage:'Mai asks for a blue shirt and then pays with cash.',passageVi:'Mai hỏi mua áo xanh rồi trả tiền mặt.',
    questions:[
      {question:'What colour is the shirt?',choices:['Blue','Green','Red'],correct:0,explanation:'The passage says blue.',explanationVi:'Bài đọc ghi màu xanh.'},
      {question:'How did Mai pay?',choices:['Card','Cash','Transfer'],correct:1,explanation:'Mai pays cash.',explanationVi:'Mai trả tiền mặt.'},
    ]}}
   return route.fulfill({json:{candidates:[{content:{parts:[{text:JSON.stringify(data)}]}}]}})
  }
  if (pathname.startsWith('/__speakly/')) return route.fulfill({status:404})
  return route.fulfill({response:await page.request.get(pathname+search)})
 })
 await page.goto(origin)
 await page.getByRole('button',{name:'Công cụ',exact:true}).click()
 await page.getByRole('button',{name:'Tạo bài luyện với AI'}).click()
 let dialog=page.getByRole('dialog',{name:'Tạo bài luyện với AI'})
 await expect(dialog).toBeVisible()
 await dialog.getByLabel('Dạng bài').selectOption('reading')
 await dialog.getByLabel('Trình độ CEFR').selectOption('A2')
 await dialog.getByLabel('Bạn muốn luyện chủ đề nào?').fill('Mua áo ở cửa hàng')
 expect(calls).toHaveLength(0)
 await dialog.getByRole('button',{name:'Tạo bài',exact:true}).click()
 await expect(dialog.getByRole('heading',{name:'Tại cửa hàng'})).toBeVisible()
 expect(calls).toHaveLength(1)
 expect(calls[0].data.contents[0].parts[0].text).toContain('Mua áo ở cửa hàng')
 await expect(dialog.getByText('Mai hỏi mua áo xanh rồi trả tiền mặt.')).toBeHidden()
 await dialog.getByText('Bản dịch tiếng Việt',{exact:true}).click()
 await expect(dialog.getByText('Mai hỏi mua áo xanh rồi trả tiền mặt.')).toBeVisible()
 await dialog.getByRole('radio',{name:'Blue',exact:true}).check()
 await dialog.getByRole('button',{name:'Kiểm tra',exact:true}).first().click()
 await expect(dialog.getByText('Đúng',{exact:true})).toBeVisible()
 await dialog.getByRole('button',{name:'Lưu bài'}).click()
 await expect(dialog.getByText('Đã lưu trên trình duyệt này.')).toBeVisible()
 expect(await dialog.evaluate(el=>el.scrollWidth<=el.clientWidth+1)).toBeTruthy()
 await page.reload()
 await page.getByRole('button',{name:'Công cụ',exact:true}).click()
 await page.getByRole('button',{name:'Tạo bài luyện với AI'}).click()
 dialog=page.getByRole('dialog',{name:'Tạo bài luyện với AI'})
 await dialog.getByRole('button',{name:'Mở bài'}).click()
 await expect(dialog.getByRole('heading',{name:'Tại cửa hàng'})).toBeVisible()
 page.once('dialog',pending=>pending.accept())
 await dialog.getByRole('button',{name:'Xóa Tại cửa hàng'}).click()
 await expect(dialog.getByText('Chưa có bài đã lưu.')).toBeVisible()
 expect(calls).toHaveLength(1)
})

test('AI settings preserves multiline in-memory studio draft on close and on save', async({page})=>{
 await page.goto('/')
 await page.getByRole('button',{name:'Tạo bài luyện với AI'}).click()
 const studio=page.getByRole('dialog',{name:'Tạo bài luyện với AI'})
 await studio.getByLabel('Dạng bài').selectOption('grammar')
 await studio.getByLabel('Trình độ CEFR').selectOption('A1')
 const draft='Luyện so sánh hơn\nTheo chủ đề mua sắm'
 await studio.getByLabel('Bạn muốn luyện chủ đề nào?').fill(draft)
 await studio.getByRole('button',{name:'Cài đặt AI để tạo bài'}).click()
 await expect(page.getByRole('dialog',{name:'Cài đặt AI'})).toBeVisible()
 await page.keyboard.press('Escape')
 await expect(studio.getByLabel('Bạn muốn luyện chủ đề nào?')).toHaveValue(draft)
 await studio.getByRole('button',{name:'Cài đặt AI để tạo bài'}).click()
 const ai=page.getByRole('dialog',{name:'Cài đặt AI'})
 await ai.locator('#key').fill('AQ.mockNoNetwork')
 await ai.getByRole('checkbox',{name:/Free Tier/}).check()
 await ai.getByRole('button',{name:'Lưu cài đặt'}).click()
 await expect(studio.getByLabel('Dạng bài')).toHaveValue('grammar')
 await expect(studio.getByLabel('Trình độ CEFR')).toHaveValue('A1')
 await expect(studio.getByLabel('Bạn muốn luyện chủ đề nào?')).toHaveValue(draft)
 expect(await page.evaluate(()=>JSON.stringify(localStorage))).not.toContain('Luyện so sánh')
})

test('topic practice is listen-first, one example per term, with replay and navigation',async({page})=>{
 const origin='http://127.0.0.1:4184'
 const calls=[]
 await page.setViewportSize({width:320,height:700})
 await page.addInitScript(()=>{speechSynthesis.speak=utterance=>{window.latestSpeech=utterance.text}})
 await page.route(origin+'/**',async route=>{
  const {pathname,search}=new URL(route.request().url())
  if (pathname==='/__speakly/config') return route.fulfill({json:{gemini:1}})
  if (pathname==='/__speakly/provider'){
   const call=route.request().postDataJSON();calls.push(call)
   const data={title:'Everyday idioms',titleVi:'Thành ngữ đời thường',payload:{items:[
    {term:'break the ice',meaningVi:'phá vỡ sự ngượng ngùng',sentence:'We play a game to break the ice.',sentenceVi:'Chúng tôi chơi trò chơi để bớt ngượng ngùng.'},
    {term:'a piece of cake',meaningVi:'một việc rất dễ',sentence:'This exam was a piece of cake.',sentenceVi:'Bài thi này rất dễ.'},
   ]}}
   return route.fulfill({json:{candidates:[{content:{parts:[{text:JSON.stringify(data)}]}}]}})
  }
  if (pathname.startsWith('/__speakly/')) return route.fulfill({status:404})
  return route.fulfill({response:await page.request.get(pathname+search)})
 })
 await page.goto(origin)
 await page.getByRole('button',{name:'Công cụ',exact:true}).click()
 await page.getByRole('button',{name:'Tạo bài luyện với AI'}).click()
 const dialog=page.getByRole('dialog',{name:'Tạo bài luyện với AI'})
 await dialog.getByLabel('Dạng bài').selectOption('topic')
 await dialog.getByRole('button',{name:'Thành ngữ',exact:true}).click()
 await dialog.getByLabel('Số mục (1–50)').fill('51')
 await expect(dialog.getByRole('button',{name:'Tạo bài',exact:true})).toBeDisabled()
 await dialog.getByLabel('Số mục (1–50)').fill('2')
 await dialog.getByRole('button',{name:'Tạo bài',exact:true}).click()
 await expect(dialog.getByRole('heading',{name:'Thành ngữ đời thường'})).toBeVisible()
 expect(calls).toHaveLength(1)
 expect(calls[0].data.contents[0].parts[0].text).toMatch(/exactly 2 distinct/)
 await expect(dialog.getByText('We play a game to break the ice.')).toHaveCount(0)
 await dialog.getByRole('button',{name:'Nghe câu mẫu'}).click()
 await expect.poll(()=>page.evaluate(()=>window.latestSpeech)).toBe('We play a game to break the ice.')
 await dialog.getByRole('button',{name:'Hiện nội dung'}).click()
 await expect(dialog.getByText('We play a game to break the ice.')).toBeVisible()
 await dialog.getByRole('button',{name:'Mục tiếp'}).click()
 await expect(dialog.getByText('Mục 2/2')).toBeVisible()
 await expect(dialog.getByText('This exam was a piece of cake.')).toHaveCount(0)
 await dialog.getByRole('button',{name:'Hiện nội dung'}).click()
 await expect(dialog.getByText('This exam was a piece of cake.')).toBeVisible()
 await expect(dialog.getByRole('button',{name:'Mục tiếp'})).toBeDisabled()
 await dialog.getByRole('button',{name:'Lưu bài'}).click()
 expect(calls).toHaveLength(1)
})

test('denied storage getter never blanks Studio and temporary exercises reopen in-session',async({page})=>{
 const origin='http://127.0.0.1:4184'
 const errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 await page.route(origin+'/**',async route=>{
  const {pathname,search}=new URL(route.request().url())
  if (pathname==='/__speakly/config') return route.fulfill({json:{gemini:1}})
  if (pathname==='/__speakly/provider') {
   const value={title:'A short meeting',titleVi:'Một cuộc họp ngắn',payload:{
    prompt:'Ask to set up a meeting.',promptVi:'Hãy hỏi đặt lịch họp.',example:'Can we meet after lunch?',
    exampleVi:'Chúng ta gặp sau bữa trưa nhé?',tip:'Suggest a specific time.',tipVi:'Hãy đề xuất một giờ cụ thể.',
   }}
   return route.fulfill({json:{candidates:[{content:{parts:[{text:JSON.stringify(value)}]}}]}})
  }
  if (pathname.startsWith('/__speakly/')) return route.fulfill({status:404})
  return route.fulfill({response:await page.request.get(pathname+search)})
 })
 await page.goto(origin)
 await page.evaluate(()=>Object.defineProperty(window,'localStorage',{configurable:true,get(){throw new DOMException('Storage denied','SecurityError')}}))
 await page.getByRole('button',{name:'Tạo bài luyện với AI'}).click()
 const dialog=page.getByRole('dialog',{name:'Tạo bài luyện với AI'})
 await expect(dialog.getByText(/Trình duyệt hiện không cho lưu dữ liệu/)).toBeVisible()
 await page.evaluate(()=>window.dispatchEvent(new StorageEvent('storage',{key:'speakly-studio-v1-example'})))
 await dialog.getByLabel('Bạn muốn luyện chủ đề nào?').fill('Xin đặt lịch họp')
 await dialog.getByRole('button',{name:'Tạo bài',exact:true}).click()
 await expect(dialog.getByRole('heading',{name:'Một cuộc họp ngắn'})).toBeVisible()
 await dialog.getByRole('button',{name:'Lưu tạm'}).click()
 await expect(dialog.getByText('Đã lưu tạm trong cửa sổ này.')).toBeVisible()
 await dialog.getByRole('button',{name:'Đóng bài'}).click()
 await dialog.getByRole('button',{name:'Mở bài'}).click()
 await expect(dialog.getByRole('heading',{name:'Một cuộc họp ngắn'})).toBeVisible()
 page.once('dialog',pending=>pending.accept())
 await dialog.getByRole('button',{name:'Xóa Một cuộc họp ngắn'}).click()
 await expect(dialog.getByText('Chưa có bài đã lưu.')).toBeVisible()
 expect(errors).toEqual([])
})

test('Studio stays reachable through mobile Tools and the desktop toolbar', async ({ page }) => {
 for (const width of [320, 375, 1440]) {
  await page.setViewportSize({ width, height: width > 400 ? 900 : 667 })
  await page.goto('/')
  await page.evaluate(() => document.fonts.ready)
  const actions = page.locator('.speakingActions')
  const studio = actions.getByRole('button', { name: 'Tạo bài luyện với AI', exact: true })
  if (width <= 900) {
    await expect(actions.getByRole('button').first()).toHaveAccessibleName('Chọn chủ đề')
    await expect(studio).toHaveCount(0)
    await actions.getByRole('button', { name: 'Công cụ', exact: true }).click()
  } else {
    await expect(actions.getByRole('button').first()).toHaveAccessibleName('Tạo bài luyện với AI')
  }
  await expect(studio).toBeInViewport({ ratio: 1 })
  await expect(page.getByRole('dialog', { name: 'Tạo bài luyện với AI' })).toHaveCount(0)
  expect(await actions.evaluate(element => element.scrollWidth <= element.clientWidth + 1)).toBeTruthy()
  await studio.click()
  await expect(page.getByRole('dialog', { name: 'Tạo bài luyện với AI' })).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(studio).toBeFocused()
 }
})
