import { useUiText } from './UiLanguage.jsx'
import { MissedCards } from './CardButton'
import React from 'react'
import { scoreText, words } from './dictation'
import { Volume2 } from 'lucide-react'
export function Recognition({ target, recording, clip, listen, readWord, disabled }) {
  const ui = useUiText()
  const { text, source, timings } = recording
  const sampleWords = words(target || '')
  const data = sampleWords.length ? scoreText([target], text) : null
  const errors = data?.edits.filter((e) => e.type !== 'correct' && e.expected) || []
  const mismatchIndex =
    errors.length === 1 ? data.edits.filter((e) => e.expected).indexOf(errors[0]) : -1
  const practicePhrase =
    mismatchIndex < 0
      ? ''
      : sampleWords.slice(Math.max(0, mismatchIndex - 1), mismatchIndex + 2).join(' ')
  const iceForIced = /\bice latte\b/i.test(text) && (!data || /\biced latte\b/i.test(target))
  const seconds = timings.at(-1)?.to - timings[0]?.from
  const gaps = timings.slice(1).filter((w, i) => w.from - timings[i].to >= 0.8)
  const provider = /^groq/i.test(source) ? 'Groq' : /^(gemini|google)/i.test(source) ? 'Google' : ''
  return (
    <section className="readingDiff">
      {provider && <small>{provider}</small>}
      <strong>
        {data
          ? 'Bản chép khớp ' + data.totals.correct + '/' + sampleWords.length + ' từ · ' + data.score + '%'
          : ui("Bản chép tự động")}
      </strong>
      <p lang="en">{text}</p>
      {data && (
        <>
          <p>
            {ui("Thiếu")} {data.totals.missing} {ui("· Khác")} {data.totals.wrong} {ui("· Thừa")} {data.totals.extra}
          </p>
          <div className="edits" lang="en">
            {data.edits.map(({ type, actual, expected }, i) => (
              <span key={i} className={type}>
                {type === 'correct' ? (
                  actual
                ) : (
                  <>
                    {actual && <del>{actual}</del>} {expected && <ins>{expected}</ins>}
                  </>
                )}
              </span>
            ))}
          </div>
          {errors.length > 0 && (
            <>
              <small>Nghe mẫu từ cần luyện</small>
              <div className="wordClips">
                {[...new Set(errors.map((e) => e.expected))].map((word) => (
                  <button disabled={disabled} key={word} onClick={() => readWord(word)}>
                    <Volume2 size={14} />
                    {word}
                  </button>
                ))}
              </div>
            </>
          )}
          <MissedCards edits={data.edits} lines={target.split(/(?<=[.!?])\s+/)} source="Luyện phát âm" />
          <small>
            Tỷ lệ so sánh từ trong bản chép với câu mẫu và tính cả từ thừa. Máy có thể nghe nhầm.
            Hãy nghe lại bản ghi để kiểm tra âm cuối, trọng âm và ngữ điệu.
          </small>
        </>
      )}
      {(iceForIced || practicePhrase) && (
        <div className="pace">
          <b>Nghe từ trong ngữ cảnh</b>
          {iceForIced ? (
            <p>
              Máy chép “ice” /aɪs/. Trong cụm “an iced latte”, máy có thể bỏ sót âm /t/ cuối của
              “iced” /aɪst/. Thử đọc chậm cả cụm, đưa đầu lưỡi lên lợi trên sau âm /s/.
            </p>
          ) : (
            <p>
              Nghe cụm “<span lang="en">{practicePhrase}</span>”, rồi thử đọc liền cụm như mẫu.
            </p>
          )}
          <div className="wordClips">
            <button
              type="button"
              disabled={disabled}
              onClick={() =>
                iceForIced
                  ? listen(
                      'slow-an-iced-latte',
                      'Could I get an iced latte, please?',
                      '/audio/0-0.mp3',
                      0.75,
                    )
                  : listen('slow-' + practicePhrase, practicePhrase, null, 0.75)
              }
            >
              <Volume2 size={14} />
              {iceForIced ? 'Nghe chậm câu mẫu' : 'Nghe chậm cụm từ'}
            </button>
          </div>
        </div>
      )}
      {timings.length >= 5 && seconds > 1 && (
        <div className="pace">
          <b>{ui("Nhịp nói")}</b> · {Math.round((60 * timings.length) / seconds)} từ/phút · {gaps.length} khoảng
          nghỉ từ 0,8 giây
          {gaps.length > 0 && (
            <small>
              Thử nghe lại sau “{timings[timings.indexOf(gaps[0]) - 1].word}”. Nếu đây là chỗ ngắt ý thì
              khoảng nghỉ có thể phù hợp.
            </small>
          )}
        </div>
      )}
      {timings.length > 0 && (
        <details>
          <summary>{ui("Nghe lại từng từ bạn nói")}</summary>
          <div className="wordClips">
            {timings.map(({ word, from, to }, i) => (
              <button
                disabled={disabled}
                key={i}
                onClick={() =>
                  listen('own-' + i, '', clip.url, 0.85, false, {
                    from: Math.max(0, from - 0.05),
                    to: to + 0.05,
                  })
                }
              >
                {word}
              </button>
            ))}
          </div>
        </details>
      )}
    </section>
  )
}
