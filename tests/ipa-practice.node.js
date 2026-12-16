import assert from 'node:assert/strict'
import { existsSync } from 'node:fs'
import test from 'node:test'
import { contrasts, isVoiced, localUsVoice } from '../src/ipaPractice.js'
import { pronunciationCue } from '../src/pronunciation-feedback.js'

test('each IPA contrast has three distinct word pairs, safe for word-only device speech', () => {
  assert.equal(new Set(contrasts.map(c => c.id)).size, 24)
  assert.equal(new Set(contrasts.flatMap(c => c.phones)).size, 37)
  const seen = new Set()
  const spellings = new Map()
  for (const { group, phones, rounds } of contrasts) {
    assert.ok(['vowel', 'glide', 'consonant'].includes(group))
    assert.equal(new Set(phones).size, 2)
    for (const phone of phones) {
      assert.ok(pronunciationCue(phone, 'vi'), phone)
      assert.ok(pronunciationCue(phone, 'en'), phone)
    }
    assert.equal(rounds.length, 3)
    for (const { before, after, words } of rounds) {
      assert.equal(new Set(words).size, 2)
      const id = [...words].sort().join(':')
      assert.equal(seen.has(id), false, id)
      seen.add(id)
      for (const [side, word] of words.entries()) {
        assert.match(word, /^[a-z]+$/i)
        const ipa = before + phones[side] + after
        if (spellings.has(word)) assert.equal(ipa, spellings.get(word), word)
        spellings.set(word, ipa)
      }
    }
  }
  assert.equal(spellings.get('ship'), 'ʃɪp')
  assert.equal(spellings.get('sheep'), 'ʃip')
  assert.equal(spellings.get('those'), 'ðoʊz')
  assert.equal(spellings.get('sing'), 'sɪŋ')
})

test('voicing is independent of spelling and all three offline sample pairs exist', () => {
  for (const phone of ['ɪ','i','ɡ','z','dʒ','ð','v','ŋ','ɝ']) assert.ok(isVoiced(phone), phone)
  for (const phone of ['t','s','k','ʃ','tʃ','θ','f','p','h']) assert.ok(!isVoiced(phone), phone)
  for (const id of ['ɛ-eɪ', 't-d', 'm-b']) {
    const words = contrasts.find(c => c.id === id).rounds[0].words
    for (const word of words) assert.ok(existsSync(new URL('../public/audio/words/' + word + '.mp3', import.meta.url)))
  }
})

test('voice selection requires US English on the device, not a remote or wrong-language speaker', () => {
  const voices = [
    { localService: true, lang: 'vi-VN' },
    { localService: false, lang: 'en-US' },
    { localService: true, lang: 'en-GB' },
  ]
  assert.equal(localUsVoice(voices), undefined)
  const us = { localService: true, lang: 'en_US' }
  assert.equal(localUsVoice([...voices, us]), us)
})

test('every practice sound has its own bilingual articulation guide and spoken progression', async () => {
  const { default: guides } = await import('../src/ipaTeacherData.js')
  const sounds = [...new Set(contrasts.flatMap(c => c.phones))]
  assert.deepEqual(Object.keys(guides).sort(), sounds.sort())
  for (const sound of sounds) {
    const guide = guides[sound]
    for (const lang of ['vi', 'en']) {
      for (const field of ['name', 'tongue', 'mouth', 'air', 'bridge', 'cue', 'mistake', 'check']) {
        const value = guide[lang][field]
        assert.ok(typeof value === 'string' && value.trim() && !/\bDemo\b/.test(value), sound + '/' + lang + '/' + field)
      }
    }
    for (const field of ['word', 'phrase', 'sentence', 'phraseVi', 'sentenceVi']) {
      assert.ok(guide[field]?.trim(), sound + '/' + field)
    }
    // A guide can span several contrasts but must model the requested side.
    const context = contrasts.filter(c => c.phones.includes(sound))
    const examples = context.flatMap(c => c.rounds.map(round => round.words[c.phones.indexOf(sound)]))
    assert.ok(examples.includes(guide.word), sound + ' → ' + guide.word)
    for (const text of [guide.phrase, guide.sentence]) {
      assert.doesNotMatch(text, /[/\\]/, 'do not send IPA symbols to speech synthesis')
      assert.ok(text.toLowerCase().split(/[^a-z]+/).includes(guide.word.toLowerCase()), text)
    }
  }
})
