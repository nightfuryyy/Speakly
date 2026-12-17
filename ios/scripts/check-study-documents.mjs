import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import vm from 'node:vm'

// Execute only the pinned, pure v60 function, never the rest of the JSX or the imported file.
const root = resolve(process.argv[2] || fileURLToPath(new URL('../../', import.meta.url)))
const code = readFileSync(resolve(root,'src/Study.jsx'),'utf8')
const body = code.match(/^function pack\([\s\S]*?^}\n/m)?.[0]
assert.ok(body && code.includes('file.size > 16000000'))
assert.equal(createHash('sha256').update(body).digest('hex'),
  'a7d3f58c8df19d017b57bf44d3fb24cb39b00d632fe4f13dc068dce7fc3cb6f9')
const pack = vm.runInNewContext('(' + body + ')', {}, {timeout:100})
const sample = {title:'Đồng nghiệp 👋',question:'What is "right"?',text:'A/B\nC!',
  tip:'Đọc lại.',phrase:'right',meaning:'đúng'}
const open = lessons => pack({format:'speakly-study-1',lessons})
const valid = open([sample,sample])
assert.equal(valid[0].id,'item-yrob5l-0')
assert.equal(valid[1].id,'item-yrob5l-1')
assert.equal(valid[0].category,'Công việc')
assert.equal(valid[0].level,'B1')
assert.equal(open(Array(100).fill(sample)).length,100)
assert.throws(()=>open(Array(101).fill(sample)))
assert.throws(()=>open([]))
for (const key of Object.keys(sample)) {
  assert.throws(()=>open([sample,{...sample,[key]:' '}]))
  assert.throws(()=>open([{...sample,[key]:'a'.repeat(1801)}]))
}
assert.throws(()=>open([{...sample,url:'https://drive.google.com.invalid/'}]))
assert.throws(()=>open([{...sample,audio:'data:text/plain;base64,QQ=='}]))
assert.equal(open([{...sample,url:'https://docs.google.com/example',
  audio:'data:audio/mpeg;base64,'+Buffer.from('ID3syntheticHeader').toString('base64')}]).length,1)
console.log('speakly-study-1: pinned web fixture, duplicate IDs, bounds and 6 fields verified; Swift checked separately.')
