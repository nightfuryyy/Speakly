import { cefrLabel } from './cefrLabel.js'
import { useUiText } from './UiLanguage.jsx'
import { Select, SpeedSelect } from './Select.jsx'
import React, { useState } from 'react'
import {
  BookOpen,
  Volume2,
  Pause,
  ArrowRight,
  ArrowLeft,
  Headphones,
  Lightbulb,
  PencilLine,
  AudioLines,
} from 'lucide-react'
import { PronunciationPanel, usePronunciationWarmup } from './PronunciationPanel.jsx'
import { useLessonPosition } from './lessonPosition'
import { useContent } from './Curriculum'
import { limitReadingText, readingCheck, readingTextLimit, splitReadingText } from './passages'

export function VoicePicker({ settings, voice, change, open, disabled }) {
  const ui = useUiText()
  return (
    <div className="voicePicker">
      <label>
        {ui("Giọng đọc")}
        <Select
          aria-label={ui("Giọng đọc")}
          disabled={disabled}
          value={voice}
          onChange={(e) => change(e.target.value)}
        >
          <option value="device">{ui("Bản thu sẵn / thiết bị")}</option>
          {settings.key && settings.provider === 'gemini' && settings.confirmed && (
            <option value="gemini">Gemini · {settings.geminiVoice || 'Kore'}</option>
          )}
          {settings.groqConfirmed && (
            <option value="groq">Groq · {settings.groqVoice || 'hannah'}</option>
          )}
        </Select>
      </label>
      <button className="keyLink" disabled={disabled} onClick={() => open('voice')}>
        <AudioLines size={16} />
        {ui("Giọng AI và tệp khóa")}
      </button>
      {voice !== 'device' && (
        <small>{ui('Khi phát, văn bản được gửi tới {provider}.', { provider: voice === 'groq' ? 'Groq Orpheus' : 'Gemini TTS' })}</small>
      )}
    </div>
  )
}
export function Reading({ Practice, settings, open, listen, off, playing, rate, setRate, onRecord, catalogPending }) {
  const ui = useUiText()
  const { passage: passages } = useContent()
  const [idx, choose] = useState(0),
    [sentence, pick] = useState(-1)
  const [draft, edit] = useState(''),
    [custom, apply] = useState(null)
  const [preferred, setVoice] = useState(null)
  useLessonPosition('passage', passages, idx, sentence, catalogPending, (slot, line) => {
    choose(slot)
    pick(line)
  })
  const article = idx < 0 ? custom : passages[idx]
  const voice = preferred?.settings === settings ? preferred.voice
    : article.deviceVoiceOnly ? 'device' : settings.voice || 'device'
  const lines = article.lines
  const warmup = usePronunciationWarmup(idx >= 0 && !catalogPending ? lines : null)
  const check = readingCheck(article, idx)
  const all = sentence === -1 || !lines[sentence]
  const target = all ? article.text ?? lines.join(' ') : lines[sentence]
  const sample = idx < 0 || article.deviceVoiceOnly
    ? null
    : '/audio/reading/' + idx + '-' + (all ? 'all' : sentence) + '.mp3'
  function select(next) {
    off()
    pick(next)
  }
  function useText() {
    const text = limitReadingText(draft).trim()
    const lines = splitReadingText(text)
    if (!lines.length) return
    apply({
      title: 'Đoạn văn của bạn',
      level: 'Tự chọn',
      text,
      lines,
      tip: 'Thử đọc từng câu, chú ý nhấn từ mang nghĩa và ngắt hơi ở dấu câu.',
    })
    choose(-1)
    select(-1)
  }
  return (
    <Practice
      key={idx + '-' + sentence + '-' + target}
      reading
      voice={voice}
      sample={target}
      topic={{ level: article.level }}
      {...{ settings, open, listen, off, playing, rate, onRecord }}
    >
      {({ practice, blocked, clip, readWord }) => {
        const say = (compare = false) =>
          listen(compare ? 'compare' : 'reader', target, sample, rate, false, {
            voice,
            after: compare ? clip?.url : null,
          })
        return (
          <div className="grid reading" data-guide-key={[idx, sentence].join(':')}>
            <section className="training card">
              <div className="readingHero">
                <div>
                  <span>
                    <BookOpen size={16} /> {cefrLabel(article.level)} · {lines.length} {ui("câu")}
                  </span>
                  <h2>{ui(article.title)}</h2>
                </div>
                <AudioLines />
              </div>
              <div className="readingBody">
                <div className="modes">
                  <button aria-pressed={all} disabled={blocked} onClick={() => select(-1)}>
                    {ui("Cả đoạn")}
                  </button>
                  <button
                    aria-pressed={!all}
                    disabled={blocked}
                    onClick={() => select(all ? 0 : sentence)}
                  >
                    {ui("Từng câu")}
                  </button>
                </div>
                <p className="passage" lang="en">
                  {lines.map((l, i) => (
                    <React.Fragment key={i}>
                      <button
                        disabled={blocked}
                        className={i === sentence ? 'selected' : ''}
                        onClick={() => select(i)}
                      >
                        {l}
                      </button>{' '}
                    </React.Fragment>
                  ))}
                </p>
                {all ? (
                  <small>{ui("Chạm vào một câu để nghe và luyện riêng.")}{article.deviceVoiceOnly && voice === 'device' ? ' ' + ui("Bài này dùng giọng đọc trên thiết bị.") : ''}</small>
                ) : (
                  <div className="lineControl">
                    <button
                      aria-label={ui("Câu trước")}
                      disabled={blocked || sentence === 0}
                      onClick={() => select(sentence - 1)}
                    >
                      <ArrowLeft />
                    </button>
                    {ui("Câu")} {sentence + 1}/{lines.length}
                    <button
                      aria-label={ui("Câu tiếp")}
                      disabled={blocked || sentence === lines.length - 1}
                      onClick={() => select(sentence + 1)}
                    >
                      <ArrowRight />
                    </button>
                  </div>
                )}
                <div className="tools">
                  <button className="sample" disabled={blocked} onClick={() => say()}>
                    {playing === 'reader' ? (
                      <>
                        <Pause />
                        {ui("Dừng phát")}
                      </>
                    ) : (
                      <>
                        <Volume2 />
                        {ui("Nghe mẫu")}
                      </>
                    )}
                  </button>
                  <SpeedSelect label={ui("Tốc độ đọc")} {...{ rate, setRate, off }} disabled={blocked} />
                </div>
                {clip && (
                  <button className="compareAB" disabled={blocked} onClick={() => say(true)}>
                    <Headphones size={18} />
                    {playing === 'compare' ? ui("Dừng so sánh") : ui("Nghe mẫu rồi nghe lại")}
                  </button>
                )}
                {practice}
                <PronunciationPanel
                  warmup={warmup}
                  text={idx >= 0 && !all ? target : null}
                  {...{ clip, blocked, playing, readWord }}
                  playOwn={() => listen('me', '', clip.url)}
                  replay={() => listen('reader', target, sample, rate, false, { voice: 'device' })}
                />
                {!clip && !blocked && (
                  <small>{ui("Ghi tối đa 90 giây · Có thể tự nghe và sửa không cần key")}</small>
                )}
                {all && check && (
                  <section className="readingCheck" aria-label={ui('Tự kiểm tra sau khi đọc')}>
                    <h3>{ui('Tự kiểm tra sau khi đọc')}</h3>
                    <p lang="en">{check.question}</p>
                    <details className="lessonAid">
                      <summary>{ui('Xem câu trả lời gợi ý')}</summary>
                      <p lang="en">{check.answer}</p>
                      <p><strong lang="en">{check.phrase}</strong> · <span lang="vi">{check.meaning}</span></p>
                      <p><strong>{ui('Nói theo cách của bạn')}</strong> · {ui(check.task)}</p>
                    </details>
                  </section>
                )}
              </div>
            </section>
            <aside>
              <section className="card readingSetup">
                <h2>
                  <BookOpen />
                  {ui("Bài đọc")}
                </h2>
                <Select
                  aria-label={ui("Chọn bài đọc")}
                  disabled={blocked}
                  value={idx}
                  onChange={(e) => {
                    choose(+e.target.value)
                    select(-1)
                  }}
                >
                  {passages.map((p, i) => (
                    <option key={i} value={i}>
                      {ui(p.title)} · {cefrLabel(p.level)}
                    </option>
                  ))}
                  {custom && <option value="-1">{ui("Đoạn văn của bạn")}</option>}
                </Select>
                <label>
                  <span>
                    <PencilLine size={16} />
                    {ui("Văn bản riêng")}
                  </span>
                  <textarea
                    aria-label={ui("Văn bản riêng")}
                    lang="en"
                    placeholder={ui("Dán đoạn tiếng Anh ở đây…")}
                    maxLength={readingTextLimit}
                    value={draft}
                    onChange={(e) => edit(limitReadingText(e.target.value))}
                  />
                </label>
                <div className="row">
                  <small>
                    {draft.length}/{readingTextLimit}
                  </small>
                  <button className="bordered" onClick={useText} disabled={!draft.trim() || blocked}>
                    {ui("Dùng đoạn này")}
                  </button>
                </div>
                <VoicePicker
                  {...{ settings, voice, open }}
                  disabled={blocked}
                  change={(v) => {
                    off()
                    setVoice({ voice: v, settings })
                  }}
                />
              </section>
              <section className="tip">
                <h2>
                  <Lightbulb />
                  {ui("Mẹo luyện đọc")}
                </h2>
                <p>{ui(article.tip)}</p>
              </section>
            </aside>
          </div>
        )
      }}
    </Practice>
  )
}
