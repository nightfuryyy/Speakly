import React, { useId, useRef, useState } from 'react'
import { ArrowRight, ArrowRightLeft, ChevronDown, Mic, Square, Volume2 } from 'lucide-react'
import { isVoiced } from './ipaPractice.js'
import { pronunciationCue } from './pronunciation-feedback.js'
import teacherData from './ipaTeacherData.js'

export function IpaTeacher({ sound, word, other, lang, t, changeSound, busy, stop, playing, playLine, repeatLine, voiceError }) {
  const [stage, setStage] = useState(0)
  const [open, setOpen] = useState(true)
  const stepButtons = useRef([])
  const id = useId()
  const model = teacherData[sound]
  const guide = model[lang]
  const steps = [t('Tạo âm', 'Shape'), t('Tự sửa', 'Check'), t('Ghép câu', 'Build up')]
  const lines = [
    ['word', t('Từ', 'Word'), model.word],
    ['phrase', t('Cụm từ', 'Phrase'), model.phrase, model.phraseVi],
    ['sentence', t('Câu', 'Sentence'), model.sentence, model.sentenceVi],
  ]

  function go(index) {
    stop()
    setStage(index)
    const button = stepButtons.current[index]
    button?.focus({ preventScroll: true })
    button?.scrollIntoView({ block: 'nearest' })
  }

  return (
    <div className="ipaTeacher">
      <div className="ipaCoachHeader">
        <button type="button" className="ipaCoachToggle" aria-expanded={open} aria-controls={id}
          disabled={busy} onClick={() => { stop(); setOpen(!open) }}>
          <span className="ipaGlyph" lang="en-fonipa">/{sound}/</span>
          <span aria-live="polite">
            <strong>{guide.name}</strong>
            <small>{isVoiced(sound) ? t('Hữu thanh', 'Voiced') : t('Vô thanh', 'Voiceless')} · {open
              ? t('Thu gọn', 'Collapse') : t('Xem cách đọc', 'How to say it')}</small>
          </span>
          <ChevronDown aria-hidden="true" size={16} />
        </button>
        <button type="button" className="ipaSwap" disabled={busy} onClick={() => { setOpen(true); changeSound() }}
          aria-label={t('Xem cách đọc âm ', 'Learn the sound ') + '/' + other + '/'}>
          <ArrowRightLeft size={16} aria-hidden="true" /><span lang="en-fonipa">/{other}/</span>
        </button>
      </div>
      {!open && <p className="ipaCue">{pronunciationCue(sound, lang)}</p>}
      <div id={id} hidden={!open}>
        {open && <>
        <div className="ipaCoachSteps" role="group" aria-label={t('Hướng dẫn từng bước', 'Step-by-step guide')}>
          {steps.map((step, i) => (
            <button key={i} type="button" disabled={busy} ref={el => { stepButtons.current[i] = el }}
              aria-pressed={stage === i} aria-controls={id + '-body'} onClick={() => go(i)}>
              <span aria-hidden="true">{i + 1}</span> {step}
            </button>
          ))}
        </div>
        <div className="ipaCoachBody" id={id + '-body'}>
          {word !== model.word && <small>
            {t('Cùng âm ', 'Same sound ')}<span lang="en-fonipa">/{sound}/</span>
            {t(' trong ', ' in ')}<b lang="en">{word}</b>{t(' và từ mẫu ', ' and the example ')}<b lang="en">{model.word}</b>.
          </small>}
          {stage === 0 && <>
            <div className="ipaBridge">
              <strong>{t('Bắt đầu từ âm tiếng Việt', 'Start from Vietnamese')}</strong>
              <p>{guide.bridge}</p>
              <small>{t('Chỉ lấy âm Việt làm mốc, không đọc thay âm Anh.', 'A starting point, not an exact match.')}</small>
            </div>
            <dl>
              <dt>{t('Lưỡi', 'Tongue')}</dt><dd>{guide.tongue}</dd>
              <dt>{t('Môi và hàm', 'Lips and jaw')}</dt><dd>{guide.mouth}</dd>
              <dt>{t('Luồng hơi', 'Air and voice')}</dt><dd>{guide.air}</dd>
            </dl>
          </>}
          {stage === 1 && <>
            <div className="ipaBridge">
              <strong>{t('Thử đọc', 'Try it')} <span lang="en-fonipa">/{sound}/</span></strong>
              <p>{guide.cue}</p>
            </div>
            <dl>
              <dt>{t('Lỗi hay gặp', 'Watch for')}</dt><dd>{guide.mistake}</dd>
              <dt>{t('Tự kiểm tra', 'Self-check')}</dt><dd>{guide.check}</dd>
            </dl>
          </>}
          {stage === 2 && <>
            <p className="ipaBuildHint">
              {t('Chú ý âm', 'Focus on')} <b lang="en-fonipa">/{sound}/</b>{t(' khi đọc từng dòng. Chọn micrô để tập nói.', ' in each line. Choose a microphone to practise.')}
            </p>
            {lines.map(([kind, label, text, vi]) => {
              const token = 'ipa:guide:' + kind
              const active = playing === token
              const Icon = active ? Square : Volume2
              return (
                <div className="ipaBuildLine" key={kind}>
                  <div>
                    <small>{label}</small>
                    <strong lang="en">{text}</strong>
                    {lang === 'vi' && vi && <small lang="vi">{vi}</small>}
                  </div>
                  <button type="button" disabled={busy}
                    aria-label={(active ? t('Dừng', 'Stop') : t('Nghe chậm', 'Listen slowly')) + ': ' + text}
                    onClick={() => playLine(token, text, kind)}><Icon size={18} aria-hidden="true" /></button>
                  <button type="button" disabled={busy}
                    aria-label={t('Tập nói', 'Practise saying') + ': ' + text}
                    onClick={() => repeatLine({ text, kind })}><Mic size={18} aria-hidden="true" /></button>
                </div>
              )
            })}
            {voiceError && <p className="ipaVoiceNote" role="alert">{voiceError}</p>}
            <small>{t('Mẫu đọc chậm dùng bản thu có sẵn hoặc giọng Anh Mỹ trên máy.',
              'Slow examples use a recording or a US English voice on this device.')}</small>
          </>}
          {stage < 2 && <button className="ipaNextStep" type="button" disabled={busy} onClick={() => go(stage + 1)}>
            {t('Tiếp: ', 'Next: ')}{steps[stage + 1]}<ArrowRight size={16} aria-hidden="true" />
          </button>}
        </div>
        </>}
      </div>
    </div>
  )
}
