// Public sentence IDs stay positional: 0-2 is not interchangeable with topic:...:2.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {mkdirSync, realpathSync, renameSync, writeFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {fileURLToPath} from 'node:url'
import {topics} from '../../src/lessons.js'
import {starterExamples} from '../../src/studyLessons.js'

const rows=topics.flatMap((topic,i)=>topic.lines.map(([front,,back],j)=>({
  id:i+'-'+j, front, back, source:topic.name
})))
const starters=starterExamples.map(([i,j,example])=>({
  id:'starter-'+i+'-'+j, front:topics[i].lines[j][0], back:topics[i].lines[j][2],
  source:topics[i].name, example:topics[i].examples?.[j]||example
}))
const data=Buffer.from(JSON.stringify({rows,starters})+'\n')
assert.equal(rows.length,176)
assert.equal(starters.length,28)
for (const group of [rows,starters]) {
  assert.equal(new Set(group.map(x=>x.id)).size,group.length)
  for(const row of group) assert.ok(row.front.trim() && row.back.trim())
}
assert.equal(createHash('sha256').update(data).digest('hex'),
  '802cce7f60ad6cd419302ba82d8e4581f0ee7cccbf38a59e18c6b07c62a4ab92',
  'Review changes to web sentence slots or starter cards before updating the fixture')
const destination=resolve(fileURLToPath(new URL('../Generated/Review',import.meta.url)))
mkdirSync(destination,{recursive:true})
assert.equal(realpathSync(destination),destination)
const path=join(destination,'index.json')
writeFileSync(path+'.new',data,{flag:'wx'})
renameSync(path+'.new',path)
console.log('Review index:', rows.length,'sentences,',starters.length,'starter cards')
