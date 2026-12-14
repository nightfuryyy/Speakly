import React, { useEffect, useRef, useState } from 'react'
import { useUiLanguage } from './UiLanguage.jsx'
import { passages } from './passages.js'

const supportedLines = new Set(passages.flatMap(p => p.lines))

const copy = {
  vi: {
    title: 'Phản hồi phát âm trên máy (beta)',
    explain: 'Bản thu hoặc tệp âm thanh không được tải lên khi dùng nút này. Lần đầu có thể tải khoảng 75 MB để chạy trên máy.',
    line: 'Chọn một câu có sẵn trong bài đọc để dùng tính năng này.',
    record: 'Ghi âm hoặc chọn tệp âm thanh ở trên trước khi kiểm tra.',
    action: 'Kiểm tra phát âm trên máy', working: 'Đang tải hoặc xử lý trên máy…',
    unclear: 'Chưa chấm được. Hãy đọc đúng câu, nói rõ hơn và thử thu lại ở nơi yên tĩnh.',
    unavailable: 'Chưa tải hoặc chạy được bộ kiểm tra trên thiết bị này. Hãy thử lại hoặc tiếp tục tự nghe bản thu.',
    unsupported: 'Tính năng này cần trình duyệt hỗ trợ trên trang HTTPS hoặc localhost. Bạn vẫn có thể nghe lại bản thu.',
    duration: 'Hãy dùng một bản thu của riêng câu này, tối đa 30 giây.',
    audio: 'Không mở được tệp âm thanh. Hãy thử bản ghi WAV khác.',
    note: 'Đây là gợi ý luyện tập, không phải điểm chính xác. Các ký hiệu /…/ là âm mẫu, không phải âm hệ thống nghe thấy.',
    matched: 'Khớp mẫu', practice: 'Nghe và thử lại', replay: 'Nghe câu mẫu',
    unclearWord: 'Không đủ rõ', credits: 'Giấy phép và nguồn mô hình',
    cues: { 'θ': 'Đặt đầu lưỡi nhẹ giữa hai hàm răng rồi thổi hơi, không rung cổ họng.',
      'ð': 'Đặt đầu lưỡi nhẹ giữa hai hàm răng rồi bật hơi có rung cổ họng.' },
  },
  en: {
    title: 'On-device pronunciation feedback (beta)',
    explain: 'This button does not upload your recording or audio file. First use may download about 75 MB to run on your device.',
    line: 'Choose one sentence from a built-in reading lesson to use this feature.',
    record: 'Record or choose an audio file above before checking.',
    action: 'Check pronunciation on this device', working: 'Downloading or processing on this device…',
    unclear: 'Could not score this recording. Read the selected sentence clearly and try again in a quiet place.',
    unavailable: 'The checker could not load or run on this device. Try again or listen back to your recording.',
    unsupported: 'This feature needs a supported browser on HTTPS or localhost. You can still listen to your recording.',
    duration: 'Use a recording of just this sentence, up to 30 seconds.',
    audio: 'Could not open the audio file. Try a different WAV recording.',
    note: 'These are practice hints, not an accuracy score. /…/ shows target sounds, not sounds the system claims you made.',
    matched: 'Matches target', practice: 'Listen and retry', replay: 'Listen to target sentence',
    unclearWord: 'Not clear enough', credits: 'Model credits and licenses',
    cues: { 'θ': 'Put your tongue tip lightly between your teeth and let air flow without voicing.',
      'ð': 'Put your tongue tip lightly between your teeth and let air flow while voicing.' },
  },
}

export function PronunciationPanel({ text, clip, blocked, replay }) {
  const t = copy[useUiLanguage()] || copy.vi
  const supported = supportedLines.has(text)
  const control = useRef()
  const [state, setState] = useState(null)
  useEffect(() => () => control.current?.abort(), [clip])
  const result = state?.clip === clip ? state.result : null
  const working = result?.status === 'working'
  const cue = result?.words?.flatMap(word => word.phones)
    .find(sound => sound.status === 'practice' && t.cues[sound.ipa])?.ipa

  async function check() {
    if (!supported || !clip || blocked || working) return
    const job = new AbortController()
    control.current = job
    setState({ clip, result: { status: 'working' } })
    try {
      const [{ scorePronunciation }, { default: targets }] = await Promise.all([
        import('./pronunciation-client.js'), import('./pronunciation-targets.json'),
      ])
      const result = await scorePronunciation(clip.blob, targets[text], job.signal)
      if (!job.signal.aborted) setState({ clip, result })
    } catch {
      if (!job.signal.aborted) setState({ clip, result: { status: 'unavailable' } })
    }
  }

  const supportsLocalScoring =
    typeof window !== 'undefined' && window.location.protocol !== 'file:' &&
    window.isSecureContext && window.Worker && window.WebAssembly &&
    (window.OfflineAudioContext || window.webkitOfflineAudioContext)
  if (!supportsLocalScoring) return <section className="pronunciationPanel" aria-label={t.title}>
    <h3>{t.title}</h3>
    <p>{t.unsupported}</p>
  </section>

  return <section className="pronunciationPanel" aria-label={t.title}>
    <h3>{t.title}</h3>
    {!supported ? <p>{t.line}</p> : <>
      <p>{t.explain} <a href={import.meta.env.BASE_URL + 'pronunciation-licenses.txt'} target="_blank" rel="noreferrer">{t.credits}</a></p>
      {!clip ? <p>{t.record}</p> :
        <button className="bordered" type="button" onClick={check} disabled={blocked || working}>{t.action}</button>}
      {result && <div role="status" aria-live="polite">
        {result.status === 'scored' ? <>
          <p>{t.note}</p>
          <ul>{result.words.map((word, index) =>
            <li key={index}>
              <strong lang="en">{word.text}</strong> · {t[word.status === 'unclear' ? 'unclearWord' : word.status]}
              <div className="pronunciationSounds">{word.phones.map((sound, i) =>
                <span key={i} data-tone={sound.status}>/{sound.ipa}/ · {t[sound.status === 'unclear' ? 'unclearWord' : sound.status]}</span>
              )}</div>
            </li>
          )}</ul>
          {cue && <p>/{cue}/ · {t.cues[cue]}</p>}
          <button type="button" className="bordered" onClick={replay} disabled={blocked}>{t.replay}</button>
        </> : <p>{t[result.status]}</p>}
      </div>}
    </>}
  </section>
}
