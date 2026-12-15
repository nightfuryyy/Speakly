import React, { lazy, Suspense, useLayoutEffect, useRef, useState } from 'react'
import { ArrowUpLeft, AudioLines, Ear, Headphones, MessageSquare, Mic, Timer } from 'lucide-react'
import { useUiText } from './UiLanguage.jsx'
import './advancedPractice.css'

const Listening = lazy(() => import('./AdvancedListening.jsx').then(m => ({ default: m.AdvancedListening })))
const Sounds = lazy(() => import('./AdvancedSounds.jsx').then(m => ({ default: m.AdvancedSounds })))
const Speaking = lazy(() => import('./AdvancedSpeaking.jsx').then(m => ({ default: m.AdvancedSpeaking })))

const exercises = [
  ['micro-dictation', Headphones, Listening, 'Nghe chép chỗ hay hụt', 'Nghe một câu ngắn, tìm đúng chỗ không bắt được lời và thử lại.'],
  ['gist-detail', Ear, Listening, 'Nghe ý chính và chi tiết', 'Nghe ý chung trước, rồi tìm chi tiết làm đổi nghĩa.'],
  ['sound-transfer', AudioLines, Sounds, 'Nghe phân biệt âm', 'Chọn từ nghe được, thử với cặp từ mới rồi tự nói và đối chiếu.'],
  ['echo-shadow', Mic, Sounds, 'Nhắc theo cụm và nhại đuổi', 'Nhắc lại từng cụm trước, rồi tập bám theo nhịp câu.'],
  ['retell-432', Timer, Speaking, 'Kể lại 4–3–2', 'Kể cùng một chuyện nhiều lượt, rồi thử với chủ đề mới.'],
  ['information-gap', MessageSquare, Speaking, 'Đóng vai có thông tin thiếu', 'Hỏi để tìm dữ kiện bị giấu, đề xuất và xác nhận thỏa thuận.'],
]

class DrillError extends React.Component {
  state = { error: false }
  static getDerivedStateFromError() { return { error: true } }
  render() {
    return this.state.error ? <p role="alert">{this.props.message}</p> : this.props.children
  }
}

export function AdvancedPractice({ listen, off, playing, wordAudio, settings, onMicActive, micInUse }) {
  const ui = useUiText()
  const [selected, setSelected] = useState('')
  const firstButton = useRef({})
  const lastButton = useRef('')
  const heading = useRef(null)
  const drill = exercises.find(([id]) => id === selected)
  const Component = drill?.[2]
  const title = drill?.[3]
  useLayoutEffect(() => {
    if (drill) heading.current?.focus()
    else if (lastButton.current) firstButton.current[lastButton.current]?.focus()
  }, [drill])

  function select(id) {
    off()
    onMicActive?.(false)
    if (id) lastButton.current = id
    setSelected(id)
  }

  return (
    <section className="advancedPractice" aria-label={ui('Bài luyện nâng cao')} data-mic={micInUse || undefined} data-active-drill={selected || undefined}>
      {!drill ? <>
        <p className="advancedIntro">{ui('Chọn theo điểm bạn hay vướng. Các bài này không cần API key; bản ghi, nếu có, chỉ ở trên thiết bị.')}</p>
        {[['Luyện nghe', exercises.slice(0, 3)], ['Luyện nói', exercises.slice(3)]].map(([group, items]) => (
          <section className="advancedGroup" key={group} aria-label={ui(group)}>
            <h2>{ui(group)}</h2>
            <ul className="advancedCards">
              {items.map(([id, Icon, , name, help]) => <li key={id}>
                <button type="button" className="advancedCard" data-advanced-drill={id}
                  aria-labelledby={'advanced-title-' + id} aria-describedby={'advanced-help-' + id}
                  ref={element => { firstButton.current[id] = element }}
                  onClick={() => select(id)}>
                  <span className="advancedIcon"><Icon size={22} aria-hidden="true" /></span>
                  <span>
                    <strong id={'advanced-title-' + id}>{ui(name)}</strong>
                    <small id={'advanced-help-' + id}>{ui(help)}</small>
                  </span>
                </button>
              </li>)}
            </ul>
          </section>
        ))}
      </> : <>
        <button type="button" className="bordered advancedBack" onClick={() => select('')}>
          <ArrowUpLeft size={17} aria-hidden="true" />{ui('Về danh sách Nâng cao')}
        </button>
        <h2 ref={heading} tabIndex={-1}>{ui(title)}</h2>
        <DrillError key={selected} message={ui('Không mở được bài luyện này. Quay lại danh sách hoặc tải lại trang.')}>
          <Suspense fallback={<p role="status">{ui('Đang mở bài luyện…')}</p>}>
            <Component kind={selected} {...{ listen, off, playing, wordAudio, settings, onMicActive }} />
          </Suspense>
        </DrillError>
      </>}
    </section>
  )
}
