import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { runInNewContext } from 'node:vm'

// Exercise the actual inline bridge without opening a YouTube URL or running WKWebView.
const swift = readFileSync(new URL('../App/YouTubePlayer.swift', import.meta.url), 'utf8')
const raw = swift.match(/<script nonce="[^"]+">([\s\S]+?)<\/script>/)?.[1]
assert.ok(raw)
const id = 'AyS3gDFheVI'
const script = raw.replaceAll('\\(lesson.clip.id)', id)

function harness({ state = -1, video = id, duration = 600 } = {}) {
  const calls = []
  const statuses = []
  let events
  let currentTime = 0
  let timer = null
  const player = {
    getVideoUrl: () => 'https://www.youtube.com/watch?v=' + video,
    getPlayerState: () => state,
    getDuration: () => duration,
    getCurrentTime: () => currentTime,
    seekTo: (seconds, ahead) => calls.push(['seek', seconds, ahead]),
    cueVideoById: ({ videoId, startSeconds }) => calls.push(['cue', videoId, startSeconds]),
    playVideo: () => assert.fail('The caption bridge must not start playback'),
  }
  const env = {
    URL,
    setInterval: callback => { assert.equal(timer, null); timer = callback; return 1 },
    clearInterval: () => { timer = null },
    window: { webkit: { messageHandlers: { playerStatus: { postMessage: value => statuses.push(value) } } } },
    YT: { Player: function (element, configuration) {
      assert.equal(element, 'clip')
      events = configuration.events
      return player
    } },
  }
  runInNewContext(script, env, { timeout: 500 })
  assert.equal(env.seekClip(102.125), 'unavailable')
  assert.equal(calls.length, 0)
  env.onYouTubeIframeAPIReady()
  return { calls, statuses, events, seek: env.seekClip, loop: env.loopClip, stop: env.stopClipLoop,
    move: (t, nextState = state, nextVideo = video) => {
      currentTime = t; state = nextState; video = nextVideo; timer?.()
    }, looping: () => timer !== null }
}
test('embedded status forwarding preserves known error codes', () => {
  const mock = harness()
  mock.events.onReady()
  for (const data of [2, 5, 100, 101, 150, 153]) mock.events.onError({ data })
  assert.deepEqual(mock.statuses, ['ready', '2', '5', '100', '101', '150', '153'])
})
test('seek starts no playback when unstarted, cued, ended or showing a different video', () => {
  for (const input of [{ state: -1 }, { state: 0 }, { state: 5 }, { state: 1, video: 'AAAAAAAAAAA' }]) {
    const mock = harness(input)
    assert.equal(mock.seek(102.125), 'sent')
    assert.deepEqual(mock.calls, [['cue', id, 102.125]])
  }
})
test('seeking a paused or playing clip uses its existing playback state', () => {
  for (const state of [1, 2]) {
    const mock = harness({ state })
    assert.equal(mock.seek(102.125), 'sent')
    assert.deepEqual(mock.calls, [['seek', 102.125, true]])
  }
})
test('reject nonnumeric and out-of-range requests without controlling the player', () => {
  const mock = harness({ state: 2, duration: 50 })
  for (const value of ['11', NaN, Infinity, -1, 86400]) assert.equal(mock.seek(value), 'unavailable')
  assert.equal(mock.seek(50), 'range')
  assert.deepEqual(mock.calls, [])
})

test('the real loop bridge respects the end boundary, pause, and source changes', () => {
  const mock = harness({ state: 1, duration: 70 })
  assert.equal(mock.loop(12.125, 14.375), 'sent')
  assert.deepEqual(mock.calls, [['seek', 12.125, true]])
  mock.move(14.374); mock.move(14.375, 2)
  assert.equal(mock.calls.length, 1)
  mock.move(14.375, 1)
  assert.equal(mock.calls.length, 2)
  assert.deepEqual(mock.calls[1], ['seek', 12.125, true])
  mock.move(9, 1)
  assert.deepEqual(mock.calls[2], ['seek', 12.125, true])
  mock.move(14.4, 1, 'AAAAAAAAAAA')
  assert.equal(mock.looping(), false)
  mock.move(15)
  assert.equal(mock.calls.length, 3)
})

test('requesting a loop never starts an unplayed video; invalid intervals and Stop disarm it', () => {
  const mock = harness({ state: -1, duration: 70 })
  assert.equal(mock.loop(12, 15), 'sent')
  mock.move(15)
  assert.deepEqual(mock.calls, [['cue', id, 12]])
  mock.stop()
  assert.equal(mock.looping(), false)
  for (const [start, end] of [[12, 12], [20, 15], [1, 71], [-1, 1], [NaN, 9], [0, Infinity]]) {
    assert.equal(mock.loop(start, end), 'range')
    assert.equal(mock.looping(), false)
  }
  assert.equal(mock.calls.length, 1)
})
