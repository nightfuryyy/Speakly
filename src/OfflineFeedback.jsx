import React, { useState } from 'react'
import { useUiText } from './UiLanguage.jsx'
import { scoreText } from './dictation.js'
import './offlineFeedback.css'

// No speech recognition here: the learner listens to their recording and
// can compare *typed* words locally. Never score pronunciation from text.
export function OfflineFeedback({ sample, chat }) {
  const ui = useUiText()
  const [draft, setDraft] = useState('')
  if (!sample) return null
  const edits = draft.trim() ? scoreText([sample], draft).edits : []
  return (
    <section className="offlineFeedback" aria-label={ui('Tự so sánh')}>
      <p><strong>{ui('Câu mẫu:')}</strong> <span lang="en">{sample}</span></p>
      {!chat && (
        <>
          <small>{ui('Nghe lại bản ghi rồi đối chiếu với mẫu. Chú ý âm cuối và từ được nhấn.')}</small>
          <details>
            <summary>{ui('Đối chiếu từng từ')}</summary>
            <label>
              {ui('Gõ lại lời bạn vừa nói')}
              <textarea lang="en" rows={2} maxLength={800} value={draft}
                onChange={event => setDraft(event.target.value)} />
            </label>
            <small>{ui('Chỉ so sánh chữ bạn gõ trên thiết bị này, không chấm phát âm.')}</small>
            {!!edits.length && (
              <div role="status">
                {edits.every(({ type }) => type === 'correct')
                  ? ui('Khớp với đáp án mẫu.')
                  : (
                    <>
                      <small>{ui('Chữ gạch ngang là từ khác hoặc thừa. Chữ gạch chân là từ trong mẫu.')}</small>
                      <div className="edits" lang="en">
                        {edits.map(({ type, actual, expected }, i) => (
                          <span key={i} className={type}>
                            {type === 'correct' ? actual : (
                              <>{actual && <del>{actual}</del>} {expected && <ins>{expected}</ins>}</>
                            )}
                          </span>
                        ))}
                      </div>
                    </>
                  )}
              </div>
            )}
          </details>
        </>
      )}
    </section>
  )
}
