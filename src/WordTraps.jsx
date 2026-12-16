import { PracticePack } from './PracticePack.jsx'
import React, { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { ChevronLeft, ChevronRight, ExternalLink, Mic, Play, Search, Square, Volume2 } from 'lucide-react'
import { record } from './audio.js'
import { localUsVoice } from './ipaPractice.js'
import { Select } from './Select.jsx'
import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import { dictionaryUrl, selectTraps, trapGroups } from './wordTraps.js'
import bundled from './wordTrapData.js'
import './wordTraps.css'

const sources = { word: bundled }

export function WordTraps(props) {
  return <PracticePack sources={sources}>{({ word }) => <WordSession {...props} items={word} />}</PracticePack>
}

function WordSession({ items, listen, off, playing, wordAudio, markMic }) {
  const filters = Object.entries(trapGroups).filter(([slug]) =>
    items.some(item => slug === 'workplace' ? item.workplace : item.group === slug))
  const lang = useUiLanguage()
  const t = (vi, en) => lang === 'en' ? en : vi
  const [query, setQuery] = useState('')
  const [group, setGroup] = useState('')
  const [selected, select] = useState('restaurant')
  const [busy, setBusy] = useState(false)
  const list = selectTraps(items, query, group)
  const index = Math.max(0, list.findIndex(row => row.word === selected))
  const item = list[index]
  function choose(word) {
    if (busy) return
    off()
    select(word)
  }
  function reset() {
    setGroup('')
    setQuery('')
    choose('restaurant')
  }
  return (
    <div className="wordTraps">
      <div className="wtSearch">
        <label>
          <Search aria-hidden="true" size={17} />
          <input type="search" autoComplete="off" spellCheck={false} disabled={busy} maxLength={80}
            aria-label={t('Tìm từ hoặc nghĩa', 'Search words or meanings')}
            placeholder={t('Từ hoặc nghĩa', 'Word or meaning')}
            value={query} onChange={e => { setQuery(e.target.value); choose('') }} />
        </label>
        <Select value={group} disabled={busy} aria-label={t('Lọc theo nhóm', 'Filter by group')}
          onChange={e => { setGroup(e.target.value); choose('') }}>
          <option value="">{t('Tất cả nhóm', 'All groups')}</option>
          {filters.map(([slug, label]) => <option value={slug} key={slug}>{t(...label)}</option>)}
        </Select>
      </div>
      <div className="wtSummary">
        <span role="status">{list.length} / {items.length} {t('từ', 'words')}</span>
        {(group || query) && <button type="button" disabled={busy} onClick={reset}>{t('Bỏ lọc', 'Clear filters')}</button>}
      </div>
      {!item ? <p>{t('Không có từ phù hợp. Thử tìm từ khác hoặc bỏ lọc.', 'No matches. Try a different word or clear the filters.')}</p> : <>
        <div className="wtPager">
          <button type="button" aria-label={t('Từ trước', 'Previous word')} disabled={busy || !index}
            onClick={() => choose(list[index - 1].word)}><ChevronLeft size={18} /></button>
          <Select aria-label={t('Danh sách từ', 'Word list')} value={item.word} disabled={busy}
            onChange={e => choose(e.target.value)}>
            {list.map((row, i) => <option key={row.word} value={row.word}>
              {i + 1}. {row.word} · {row[lang].meaning}
            </option>)}
          </Select>
          <button type="button" aria-label={t('Từ tiếp', 'Next word')} disabled={busy || index === list.length - 1}
            onClick={() => choose(list[index + 1].word)}><ChevronRight size={18} /></button>
        </div>
        <WordCard key={item.word} {...{ item, lang, t, listen, off, playing, wordAudio, busy, setBusy, markMic }} />
      </>}
    </div>
  )
}

function WordCard({ item, lang, t, listen, off, playing, wordAudio, busy, setBusy, markMic }) {
  const ui = useUiText()
  const [part, setPart] = useState('word')
  const [error, setError] = useState('')
  const [mic, setMic] = useState('idle')
  const [take, setTake] = useState(null)
  const session = useRef(null)
  const action = useRef(null)
  const previousBusy = useRef(false)
  const alert = useRef(null)
  const info = item[lang]
  const target = item[part]
  const duration = part === 'sentence' ? 12 : 6
  const source = dictionaryUrl(item.source)
  const parts = { word: t('Từ', 'Word'), phrase: t('Cụm từ', 'Phrase'), sentence: t('Câu', 'Sentence') }
  const voiceError = t('Chưa phát được mẫu này. Bạn có thể mở Cambridge để nghe từ hoặc tự đọc và ghi âm.',
    'This sample is unavailable. Open Cambridge to hear the word or read and record it yourself.')
  const messages = {
    sample: voiceError,
    replay: t('Chưa phát được bản thu. Thử ghi lại.', 'Could not play your recording. Try recording again.'),
    silent: t('Chưa nghe rõ tiếng. Thử lại gần micrô hơn.', 'No speech detected. Move closer and retry.'),
    hidden: t('Đã hủy ghi âm khi bạn rời trang.', 'Recording cancelled when you left the page.'),
  }
  function stop() {
    off()
    setError('')
  }
  function switchPart(next) {
    if (busy || part === next) return
    stop()
    setTake(null)
    setPart(next)
  }
  function sample(token, text, speed, after) {
    if (busy) return
    setError('')
    const clip = text === item.word ? wordAudio(text) : null
    const voice = clip ? undefined : localUsVoice(window.speechSynthesis?.getVoices?.() || [])
    if (!clip && !voice) {
      off()
      setError('sample')
      return
    }
    listen(token, text, clip, speed, false, {
      voice: 'device', deviceVoice: voice, after, onFailure: () => setError('sample'),
    })
  }
  function finish(nextError = '') {
    session.current = null
    markMic('word-traps', false)
    setBusy(false)
    setMic('idle')
    setError(nextError)
  }
  function cancel(reason) {
    session.current?.controller.abort()
    finish(reason)
  }
  async function capture() {
    if (session.current || document.hidden) return
    stop()
    const current = { controller: new AbortController() }
    session.current = current
    markMic('word-traps', true)
    setBusy(true)
    setMic('pending')
    try {
      current.finish = await record(current.controller.signal, () => {}, blob => {
        if (session.current !== current) return
        finish(blob ? '' : 'silent')
        if (blob) setTake(URL.createObjectURL(blob))
      }, duration)
      if (session.current === current) setMic('recording')
    } catch (error) {
      if (session.current === current) finish(ui(error.message))
    }
  }
  const onHide = useEffectEvent(() => {
    if (document.hidden) {
      off()
      if (session.current) cancel('hidden')
    }
  })
  useEffect(() => {
    window.speechSynthesis?.getVoices?.()
    document.addEventListener('visibilitychange', onHide)
    return () => document.removeEventListener('visibilitychange', onHide)
  }, [])
  useLayoutEffect(() => () => {
    const pending = session.current
    session.current = null
    pending?.controller.abort()
    if (pending) markMic('word-traps', false)
  }, [markMic])
  useEffect(() => () => { if (take) URL.revokeObjectURL(take) }, [take])
  const timedOut = useEffectEvent(() => {
    off()
    setError(playing === 'traps:mine' ? 'replay' : 'sample')
  })
  useEffect(() => {
    if (!playing.startsWith('traps:')) return
    const id = setTimeout(() => timedOut(), playing === 'traps:compare' ? 32000 : 18000)
    return () => clearTimeout(id)
  }, [playing])
  useLayoutEffect(() => {
    if (error) alert.current?.scrollIntoView({ block: 'nearest' })
  }, [error])
  useLayoutEffect(() => {
    if (busy || previousBusy.current) action.current?.focus()
    previousBusy.current = busy
  }, [busy, mic])
  const Hear = playing === 'traps:word' ? Square : Volume2
  return (
    <article className="wtCard">
      <div className="wtHeading">
        <div aria-live="polite">
          <small>{t(...trapGroups[item.group])} · {t('Anh Mỹ', 'US English')}</small>
          <h3 lang="en">{item.word}</h3>
          <p>{info.meaning}</p>
        </div>
        <button type="button" className="wtSample" disabled={busy} aria-label={
          (playing === 'traps:word' ? t('Dừng', 'Stop') : t('Nghe', 'Listen to')) + ' ' + item.word}
          onClick={() => sample('traps:word', item.word, 1)}>
          <Hear size={20} aria-hidden="true" />{playing === 'traps:word' ? t('Dừng', 'Stop') : t('Nghe', 'Listen')}
        </button>
      </div>
      <div className="wtStress">
        <strong lang="en-fonipa">/{item.ipa}/</strong>
        <div className="wtBeats" aria-hidden="true">
          {item.syllables.map((beat, i) => <span lang="en-fonipa" key={i} data-stressed={i === item.stress}>{beat}</span>)}
        </div>
        <small>{item.syllables.length > 1
          ? t('Nhấn âm tiết thứ ', 'Stress syllable ') + (item.stress + 1) + ': /' + item.syllables[item.stress] + '/.'
          : t('Mẫu này có một âm tiết.', 'This example has one syllable.')}</small>
      </div>
      {info.note && <small>{info.note}</small>}
      <div className="wtCoaching">
        <p><b>{t('Dễ nhầm', 'Watch for')}: </b>{info.trap}</p>
        <p><b>{t('Cách sửa', 'Try this')}: </b>{info.fix}</p>
        <p><b>{t('Tự kiểm tra', 'Self-check')}: </b>{info.check}</p>
      </div>
      <div className="wtPractice">
        <div className="wtTabs" role="group" aria-label={t('Chọn nội dung luyện', 'Practice target')}>
          {Object.entries(parts).map(([key, label]) => (
            <button key={key} type="button" disabled={busy} aria-pressed={part === key} onClick={() => switchPart(key)}>
              {label}
            </button>
          ))}
        </div>
        <div className="wtTarget" aria-live="polite">
          <strong lang="en">{target}</strong>
          {part !== 'word' && lang === 'vi' && <small>{info[part]}</small>}
        </div>
        <div className="wtActions">
          {!busy ? <>
            <button type="button" onClick={() => sample('traps:slow', target, .82)}>
              {playing === 'traps:slow' ? <><Square size={16}/>{t('Dừng mẫu', 'Stop sample')}</> :
                <><Volume2 size={16}/>{t('Nghe chậm', 'Play slowly')}</>}
            </button>
            <button className="wtRecord" ref={action} type="button" onClick={capture}>
              <Mic size={16} />{take ? t('Ghi lại', 'Record again') : t('Ghi âm', 'Record')}
            </button>
            {take && <>
              <button type="button" onClick={() => {
                setError('')
                listen('traps:mine', '', take, 1, false, { voice: 'device', onFailure: () => setError('replay') })
              }}>
                {playing === 'traps:mine' ? <><Square size={16}/>{t('Dừng', 'Stop')}</> :
                  <><Play size={16}/>{t('Bản thu', 'My take')}</>}
              </button>
              <button type="button" onClick={() => sample('traps:compare', target, .82, take)}>
                {playing === 'traps:compare' ? t('Dừng so sánh', 'Stop comparison') : t('Mẫu rồi bản thu', 'Sample then me')}
              </button>
            </>}
          </> : <>
            {mic === 'recording' && <button className="wtRecord" ref={action} type="button" onClick={() => session.current?.finish?.()}>
              <Square size={16} />{t('Dừng thu', 'Stop recording')}
            </button>}
            <button type="button" ref={mic === 'pending' ? action : null} onClick={() => cancel('')}>
              {t('Hủy', 'Cancel')}
            </button>
          </>}
        </div>
        {busy && <p role="status">{mic === 'pending' ? t('Đang chờ quyền dùng micrô…', 'Waiting for microphone…') :
          t('Đang ghi âm: ', 'Recording: ')}{mic === 'recording' && target}</p>}
        <small>{t('Thu tối đa ', 'Record up to ') + duration + t(' giây. Bản thu chỉ ở máy này, tự xóa khi đổi nội dung hoặc đóng. Tự so sánh, không chấm điểm.',
          ' seconds. Your recording stays on this device until you switch targets or close. Self-comparison only, no score.')}</small>
      </div>
      {!busy && <div ref={alert}>
        {error && <p role="alert">{messages[error] || error}</p>}
        {source && <div className="wtSource">
          <a href={source} target="_blank" rel="noopener noreferrer" referrerPolicy="no-referrer" onClick={stop}>
            {t('Nghe từ trên Cambridge', 'Hear the word on Cambridge')}<ExternalLink size={15} aria-hidden="true"/>
          </a>
          <small>{t('Chọn loa US trong từ điển. Giọng đọc trên máy có thể dùng một biến thể khác.',
            'Choose the US speaker in the dictionary. Your device may use a different variant.')}</small>
        </div>}
      </div>}
    </article>
  )
}
