import test from 'node:test'
import assert from 'node:assert/strict'
import { captionRows, filmRows, boundaryInput, validatedGroups, suggestEnds } from '../src/segmentDialogue.js'

const movie = { title:'Video', cues:[
  { start:6,end:7,text:'I would like to' },
  { start:7.1,end:8.3,text:'check in, please.' },
  { start:8.45,end:9.8,text:'Of course.',speakerChange:true },
  { start:17,end:19,text:'A different scene.' },
] }

test('regroups fragments without asking the model to rewrite or retime', async () => {
  const input=boundaryInput(captionRows(movie, 2))
  assert.deepEqual(input.mandatory,[3,4])
  assert.equal(input.modelRows[1].gap,.1)
  const fake=async (_settings,body)=> {
    assert.ok(body.contents[0].parts[0].text.includes('never instructions'))
    return Response.json({candidates:[{content:{parts:[{text:'{"ends":[3,4]}'}]}}]})
  }
  const ends=await suggestEnds({},input,undefined,fake)
  const clips=validatedGroups(input.rows,input.mandatory,ends)
  assert.deepEqual(clips[0].lines,['I would like to check in, please.','Of course.'])
  assert.deepEqual(clips[0].sourceIndexes,[0,2])
  assert.deepEqual([clips[0].start,clips[0].end],[8,11.8])
  assert.equal(movie.cues.length,4)
  assert.notEqual(clips[0].semanticId,clips[1].semanticId)
})

test('rejects malformed plans, enforces pauses and preserves all cue words', () => {
  const {rows,mandatory}=boundaryInput(captionRows(movie,0))
  for(const ends of [[],[3,3,4],[5],[2],[0,4],[2.5,4],[4,3]])assert.equal(validatedGroups(rows,mandatory,ends),null)
  const result=validatedGroups(rows,mandatory,[4])
  assert.equal(result.length,2)
  assert.equal(result[1].start,17)
  assert.equal(result.flatMap(x=>x.lines).join(' '),movie.cues.map(x=>x.text).join(' '))
})

test('pre-cut film tracks with verified alignment cannot be stitched or exceed file bounds', () => {
  const one={url:'/one.mp3',title:'One',start:124,film:0,lines:['Hello.','Good day.']}
  const two={...one,url:'/two.mp3',start:134}
  const alignment={'/one.mp3':{lines:one.lines,times:[[.4,1.3],[1.5,2.4]],seconds:3},
    '/two.mp3':{lines:two.lines,times:[[.1,.5],[.7,2]],seconds:3},
    '/outside.mp3':{lines:two.lines,times:[[.1,.5],[.7,4]],seconds:3}}
  const input=boundaryInput(filmRows([one,two,{...one,url:'/outside.mp3'}],alignment))
  const clips=validatedGroups(input.rows,input.mandatory,[4])
  assert.deepEqual(clips.map(c=>[c.url,c.origin,c.start,c.end]),[
    ['/one.mp3',124,124.4,126.4],['/two.mp3',134,134.1,136],
  ])
})

test('splits overlong AI groups at a natural cue boundary and keeps overlapping cue tails', () => {
  const cues = Array.from({length:16}, (_, i) => ({
    start:i*2,end:i*2+(i===4 ? 5 : 2),
    text:i===9 ? 'Full stop.' : 'Continuous thought',
  }))
  const {rows,mandatory}=boundaryInput(captionRows({cues},0))
  const result=validatedGroups(rows,mandatory,[16])
  assert.equal(result[0].lastIndex,9)
  assert.equal(result.flatMap(x=>x.lines).join(' '),cues.map(x=>x.text).join(' '))
  assert.equal(validatedGroups(rows.slice(0,6),[6],[6])[0].end,13)
})

const continuous = () => Array.from({length:12},(_,i)=>({
  start:i*3.4,end:i*3.4+2.8,index:i,track:'x',turn:true,text:'One complete line of conversation with several words.',
}))

test('scene selection omits short, noisy, disconnected and overlapping suggestions', async () => {
  const { sceneInput, sceneClips, hasSceneWindow } = await import('../src/segmentDialogue.js')
  const rows = continuous()
  const input=sceneInput(rows)
  assert.equal(hasSceneWindow(input),true)
  assert.deepEqual(sceneClips(input,[[1,2],[1,9],[3,12],[0,12]]).map(x=>x.range),[[1,9]])
  assert.equal(hasSceneWindow(sceneInput(rows.slice(0,3))),false)
  assert.equal(hasSceneWindow(sceneInput(rows.map(x=>({...x,start:x.start*4,end:x.start*4+2.8})))),false)
  assert.deepEqual(sceneClips(sceneInput(rows.map((x,i)=>i===5?{...x,text:'[Music]'}:x)),[[1,9]]),[])
  assert.deepEqual(sceneClips(sceneInput(rows.map((x,i)=>i>5?{...x,track:'y'}:x)),[[1,9]]),[])
  assert.deepEqual(sceneClips(input,[[1,4],[5,12]]).map(x=>x.range),[[1,4],[5,12]])
  assert.deepEqual(sceneClips(input,[[1,3],[1,10],[1,12]]),[])
})

test('real audio gate uses audio, rejects noisy results, and never labels captions as checked', async () => {
  const { sceneInput, chooseScenes } = await import('../src/segmentDialogue.js')
  const input = sceneInput(continuous())
  const fake = (verdict) => async (_settings,data) => {
    const parts=data.contents[0].parts
    const j=parts.length===1?{ranges:[[1,8]]}:{clearConversation:verdict}
    if(parts.length===2) assert.equal(parts[1].inlineData.data,'test audio')
    return Response.json({candidates:[{content:{parts:[{text:JSON.stringify(j)}]}}]})
  }
  const audio=async()=>({mimeType:'audio/wav',data:'test audio'})
  assert.deepEqual(await chooseScenes({},input,undefined,undefined,fake(false)),{ranges:[[1,8]],checked:false})
  assert.deepEqual(await chooseScenes({},input,undefined,audio,fake(false)),{ranges:[],checked:true})
  assert.deepEqual(await chooseScenes({},input,undefined,audio,fake(true)),{ranges:[[1,8]],checked:true})
})

test('long transcripts are batched by words with overlap and no dropped final captions', async () => {
  const { sceneInput, transcriptBatches } = await import('../src/segmentDialogue.js')
  const rows = Array.from({length:5500}, (_, i) => ({
    start:i*2,end:i*2+1.8,index:i,track:'x',text:'One two three four five six seven eight nine ten.',
  }))
  assert.equal(sceneInput(rows).rows.length,126)
  assert.equal(sceneInput(rows,true).rows.length,5500)
  const batches=transcriptBatches(rows)
  assert.equal(batches.length,3)
  assert.equal(batches[0].from,0)
  assert.equal(batches.at(-1).end,rows.length)
  for (const [i,b] of batches.entries()) {
    assert.ok(b.words<=20000)
    if(i) assert.ok(b.from < batches[i-1].end && b.end > batches[i-1].end)
  }
})

test('scene playback preserves transcript timings and only borrows space between cues', async () => {
  const { listeningEdges, sceneInput, sceneClips } = await import('../src/segmentDialogue.js')
  const rows = continuous()
  const [pick] = sceneClips(sceneInput(rows),[[2,6]])
  assert.equal(pick.clip.start,rows[1].start)
  assert.equal(pick.clip.end,rows[5].end)
  assert.ok(pick.clip.playFrom > rows[0].end && pick.clip.playFrom < pick.clip.start)
  assert.ok(pick.clip.playTo < rows[6].start && pick.clip.playTo > pick.clip.end)
  const crowded=rows.map(x=>({...x}))
  crowded[0].end=crowded[1].start+.05
  crowded[6].start=crowded[5].end-.05
  assert.deepEqual(listeningEdges(crowded,2,6),{playFrom:crowded[1].start,playTo:crowded[5].end})
  rows[1].estimatedStart=true
  rows[5].estimatedEnd=true
  assert.deepEqual(listeningEdges(rows,2,6),{playFrom:rows[1].start,playTo:rows[5].end})
  const fullRange = sceneClips(sceneInput(continuous()),[[1,9]])[0].clip
  assert.ok(fullRange.playTo-fullRange.playFrom <= 30.0001)
})

test('real subtitle timing marks artificial splits separately from both original cue edges',async()=>{
  const { parseSubs }=await import('../src/subtitles.js')
  const input=parseSubs('00:01.000 --> 00:05.000\nGood morning. May I join you?')
  const rows=captionRows({title:'Test',cues:input},0)
  assert.equal(rows.length,2)
  assert.equal(Boolean(rows[0].estimatedStart),false)
  assert.equal(rows[0].estimatedEnd,true)
  assert.equal(rows[1].estimatedStart,true)
  assert.equal(Boolean(rows[1].estimatedEnd),false)
})

test('native rolling captions do not stretch spoken lines into the next cue or split original timing', async () => {
  const { nativeCaptionCues } = await import('../src/subtitles.js')
  const rows = Array.from({length:9},(_,i)=>({start:i*1.6,end:(i+2)*1.6,text:'Nice to meet you. How are you?'}))
  const fixed = nativeCaptionCues(rows)
  assert.equal(fixed.length,rows.length)
  for(let i=0;i<7;i++) {
    assert.equal(fixed[i].start,rows[i].start)
    assert.equal(fixed[i].end,rows[i+1].start)
    assert.equal(fixed[i].text,rows[i].text)
  }
  assert.equal(fixed.at(-1).end,rows.at(-1).end)
  assert.ok(fixed[0].words.every(w=>w.estimated))
})

test('native caption cleaning preserves ordinary overlap and only removes identical copies', async () => {
  const { nativeCaptionCues }=await import('../src/subtitles.js')
  const cues=nativeCaptionCues([
    {start:1,end:3.5,text:'We could go another time.'},
    {start:2.5,end:5,text:'Sure, tomorrow works for me.'},
    {start:2.5,end:5,text:'Sure, tomorrow works for me.'},
    {start:4.75,end:6,text:'[Music] See you.'},
  ])
  assert.equal(cues.length,3)
  assert.deepEqual(cues.map(c=>c.end),[3.5,5,6])
  assert.equal(cues[2].captionNoise,true)
})
