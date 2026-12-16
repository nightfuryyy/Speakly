import { cefrLabel } from './cefrLabel.js'
import { PracticePack } from './PracticePack.jsx'
import React, { useState, useRef, useId } from 'react'
import { ArrowLeft, ArrowRight } from 'lucide-react'
import { Select } from './Select.jsx'
import { useUiLanguage } from './UiLanguage.jsx'
import { workTopics, splitExample, sameExpression } from './workVocabulary.js'
import bundled from './workVocabularyData.json'
import './workVocabulary.css'

const sources = { vocabulary: bundled }

function Exercise({ row, t, recall }) {
  const [answer, setAnswer] = useState('')
  const prompt = useRef(null)
  const title = useRef(null)
  const [result, setResult] = useState('')
  const split = splitExample(row)
  const hide = recall && split && result !== 'correct' && result !== 'reveal'
  function show(next) {
    setResult(next)
    requestAnimationFrame(() => title.current?.focus())
  }
  return (
    <article className="wvContext">
      {hide
        ? <h3 lang="vi">{row.meaningVi}</h3>
        : <><h3 lang="en" tabIndex={-1} ref={title}>{row.term}</h3><p lang="vi">{row.meaningVi}</p></>}
      <div className="wvExample">
        <p lang="en">{split ? <>{split[0]}{hide ? <span className="wvGap" aria-label="blank">_____</span>
          : <mark>{split[1]}</mark>}{split[2]}</> : row.example}</p>
        <p lang="vi">{row.exampleVi}</p>
      </div>
      {hide && <form onSubmit={event => {
        event.preventDefault()
        if (sameExpression(answer, row.term)) show('correct')
        else { setResult('retry'); prompt.current?.focus() }
      }}>
        <label>
          {t('Điền cụm tiếng Anh còn thiếu', 'Fill in the missing English phrase')}
          <input ref={prompt} type="text" autoComplete="off" autoCapitalize="none" autoCorrect="off" spellCheck="false" lang="en"
            value={answer} maxLength={140} onChange={event => { setAnswer(event.target.value); setResult('') }} />
        </label>
        <div className="wvActions">
          <button type="submit" className="primary" disabled={!answer.trim()}>{t('Kiểm tra', 'Check')}</button>
          <button type="button" className="bordered" onClick={() => show('reveal')}>{t('Xem đáp án', 'Reveal')}</button>
        </div>
      </form>}
      <div role="status" className="wvResult">
        {result === 'retry' && t('Chưa khớp với cụm mẫu. Thử lại hoặc xem đáp án.', 'Not the target phrase. Try again or reveal it.')}
        {result === 'correct' && t('Đúng cụm mẫu!', 'That’s the target phrase!')}
        {result === 'reveal' && <>{t('Cụm mẫu: ', 'Target phrase: ')}<span lang="en">{row.term}</span></>}
      </div>
      {!hide && <p className="wvNote">{t(row.noteVi, row.noteEn)}</p>}
      {recall && !hide && <button type="button" className="bordered" onClick={() => {
        setResult(''); setAnswer(''); requestAnimationFrame(() => prompt.current?.focus())
      }}>{t('Thử lại', 'Try again')}</button>}
    </article>
  )
}

export function WorkVocabulary() {
  return <PracticePack sources={sources}>{({ vocabulary }) => <VocabularySession data={vocabulary} />}</PracticePack>
}

function VocabularySession({ data }) {
  const groups = Object.entries(workTopics).map(([id, name]) => ({
    id, name, cards: data.filter(row => row.topic === id),
  })).filter(group => group.cards.length)
  const lang = useUiLanguage()
  const t = (vi, en) => lang === 'vi' ? vi : en
  const [topic, setTopic] = useState(groups[0]?.id)
  const [index, setIndex] = useState(0)
  const [recall, setRecall] = useState(false)
  const panel = useRef(null)
  const id = useId()
  const group = groups.find(item => item.id === topic)
  const row = group?.cards[index]
  if (!row) return <p role="alert">{t('Chưa có cụm từ cho chủ đề này.', 'No phrases in this topic yet.')}</p>
  function changeTopic(next) { setIndex(0); setTopic(next) }
  function move(next) {
    setIndex(next)
    requestAnimationFrame(() => {
      panel.current?.focus({ preventScroll: true })
      panel.current?.scrollIntoView({ block: 'nearest' })
    })
  }
  return (
    <div className="wvBody">
      <div className="wvPicker">
        <strong>{groups.length} {t('chủ đề', 'topics')} · {data.length} {t('cụm từ', 'phrases')}</strong>
        <label className="wvMobileTopics">{t('Chủ đề', 'Topic')}
          <Select value={topic} onChange={e => changeTopic(e.target.value)}>
            {groups.map(item => <option key={item.id} value={item.id}>{t(...item.name)} ({item.cards.length})</option>)}
          </Select>
        </label>
        <div className="wvTopicList" role="group" aria-label={t('Chủ đề', 'Topic')}>
          {groups.map(item => <button type="button" key={item.id} aria-pressed={item.id === topic}
            onClick={() => changeTopic(item.id)}>
            <span>{t(...item.name)}</span><small>{item.cards.length}</small>
          </button>)}
        </div>
      </div>
      <div className="wvCard">
        <div className="wvMode" role="group" aria-label={t('Cách học', 'Study mode')}>
          <button type="button" aria-pressed={!recall} onClick={() => setRecall(false)}>{t('Học cụm từ', 'Study')}</button>
          <button type="button" aria-pressed={recall} onClick={() => setRecall(true)}>{t('Thử nhớ', 'Recall')}</button>
        </div>
        {!recall && <Select value={row.id} aria-label={t('Chọn cụm từ', 'Choose a phrase')}
          onChange={e => setIndex(group.cards.findIndex(item => item.id === e.target.value))}>
          {group.cards.map((item, n) => <option key={item.id} value={item.id}>{n + 1}. {item.term}</option>)}
        </Select>}
        <div ref={panel} tabIndex={-1} role="group" aria-labelledby={id}>
          <p className="wvCounter" aria-live="polite" id={id}>
            {t(...group.name)} · {cefrLabel(row.level)} · {index + 1}/{group.cards.length}
          </p>
          <Exercise key={row.id + ':' + recall} {...{ row, t, recall }} />
        </div>
        <div className="wvNav">
          <button type="button" className="bordered" disabled={!index} onClick={() => move(index - 1)}>
            <ArrowLeft size={16} aria-hidden="true" />{t('Trước', 'Previous')}
          </button>
          <button type="button" className="bordered" disabled={index + 1 === group.cards.length} onClick={() => move(index + 1)}>
            {t('Tiếp', 'Next')}<ArrowRight size={16} aria-hidden="true" />
          </button>
        </div>
      </div>
    </div>
  )
}
