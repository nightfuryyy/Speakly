import test from 'node:test'
import assert from 'node:assert/strict'
import { clockText, elapsedSeconds, gapScenes, retellTimes, storyPairs } from '../src/advanced-speaking-data.js'

test('each three-point story has its own unfamiliar transfer and both paces keep one duration per round', () => {
  assert.deepEqual(retellTimes.standard, [240, 180, 120])
  assert.deepEqual(retellTimes.gentle, [30, 30])
  const prompts = new Set()
  for (const pair of storyPairs) {
    assert.equal(pair.length, 2)
    for (const story of pair) {
      assert.equal(story.title.length, 2)
      assert.equal(new Set(story.points).size, 3)
      assert.equal(prompts.has(story.prompt), false)
      prompts.add(story.prompt)
    }
  }
})

test('elapsed time is clamped at both ends; the pause between ticks never extends a round', () => {
  assert.equal(elapsedSeconds(1200, 1000, 240), 0)
  assert.equal(elapsedSeconds(1200, 2199, 240), 0)
  assert.equal(elapsedSeconds(1200, 91240, 240), 90)
  assert.equal(elapsedSeconds(1200, 300000, 240), 240)
  assert.equal(clockText(240), '4:00')
  assert.equal(clockText(61), '1:01')
  assert.equal(clockText(30), '0:30')
  assert.equal(clockText(0), '0:00')
})

test('every two-sided scenario has a unique question, feasible plan and explicit confirmation per role', () => {
  assert.ok(gapScenes.length >= 3)
  for (const scene of gapScenes) {
    assert.equal(scene.rounds.length, 2)
    const [first, second] = scene.rounds
    assert.notDeepEqual(first.brief, second.brief)
    assert.notEqual(first.ask.find(a => a.advances).reply, second.ask.find(a => a.advances).reply)
    for (const round of scene.rounds) {
      assert.equal(round.brief.length, 2)
      for (const options of [round.ask, round.plan, round.confirm]) {
        assert.equal(new Set(options.map(o => o.line)).size, 3)
        assert.equal(options.filter(o => o.advances).length, 1)
        assert.ok(options.every(o => o.reply && o.line))
      }
      assert.ok(round.ask.find(o => o.advances).line.endsWith('?'))
      assert.equal(round.confirm.find(o => o.line === 'Great, thanks!').advances, false)
    }
  }
})
