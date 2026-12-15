import React, { useEffect, useRef, useState, useSyncExternalStore } from 'react'
import { AudioLines, Check, ChevronRight, CircleAlert, CircleHelp, Pause, Play, Volume2, X } from 'lucide-react'
import { useUiLanguage } from './UiLanguage.jsx'
import { passages } from './passages.js'
import { createPronunciationWarmup } from './pronunciation-warmup.js'
import { feedbackWords, pronunciationCue } from './pronunciation-feedback.js'

const supportedLines = new Set(passages.flatMap(p => p.lines))
const copy = {
  vi: {
    title: 'Kiểm tra phát âm trên máy',
    explain: 'Nút “Kiểm tra phát âm trên máy” không gửi bản thu lên mạng.',
    background: 'Pronunciada đang tải ngầm. Lần đầu có thể cần khoảng 75 MB.',
    manual: 'Pronunciada sẽ tải khi bạn bấm kiểm tra (lần đầu khoảng 75 MB).',
    stop: 'Dừng tải', ready: 'Đã tải xong Pronunciada.',
    line: 'Chọn một câu có sẵn trong bài đọc để dùng tính năng này.',
    record: 'Ghi âm hoặc chọn tệp âm thanh ở trên trước khi kiểm tra.',
    action: 'Kiểm tra phát âm trên máy', again: 'Kiểm tra lại', cancel: 'Hủy kiểm tra',
    preparing: 'Đang kiểm tra bản thu…', model: 'Đang tải mô hình', checking: 'Đang tìm mô hình trên máy…', cache: 'Đang đọc mô hình trên máy',
    cached: 'từ bộ nhớ đệm', verifying: 'Đang kiểm tra tệp mô hình…',
    engine: 'Đang khởi động bộ phân tích…', engineHint: 'Lần đầu có thể cần tải thêm khoảng 13 MB.',
    scoring: 'Đang đối chiếu từng âm…',
    cancelled: 'Đã hủy kiểm tra. Bản thu vẫn còn để bạn thử lại.',
    timeout: 'Quá trình kiểm tra bị gián đoạn. Hãy kiểm tra kết nối mạng rồi thử lại với bản thu này.',
    unclear: 'Chưa chấm được. Hãy đọc đúng câu, nói rõ hơn và thử thu lại ở nơi yên tĩnh.',
    unavailable: 'Chưa tải hoặc chạy được bộ kiểm tra trên thiết bị này. Hãy thử lại hoặc tiếp tục tự nghe bản thu.',
    unsupported: 'Tính năng này cần trình duyệt hỗ trợ trên trang HTTPS hoặc localhost. Bạn vẫn có thể nghe lại bản thu.',
    duration: 'Hãy dùng một bản thu của riêng câu này, tối đa 30 giây.',
    audio: 'Không mở được tệp âm thanh. Hãy thử bản ghi WAV khác.',
    note: 'Các ký hiệu /…/ là âm mẫu, không phải âm máy nghe được. Đây là gợi ý luyện tập, không phải điểm số.',
    matched: 'Khớp mẫu', practice: 'Cần luyện', uncertain: 'Chưa rõ',
    summary: (practice, unclear) => practice ? practice + ' từ cần luyện' :
      unclear ? unclear + ' từ chưa đủ rõ' : 'Các từ đều khớp mẫu',
    choose: 'Chọn một từ để xem từng âm.', word: 'Từ', next: 'Từ cần luyện tiếp theo', focus: 'Từ cần luyện',
    sounds: 'Âm mẫu', first: 'Âm đầu', last: 'Âm cuối', single: 'Âm duy nhất', middle: i => 'Âm thứ ' + i,
    unclearSound: 'Chưa nghe đủ rõ để nhận xét âm này. Hãy thử đọc lại cả từ.',
    unclearWord: 'Chưa nghe đủ rõ để nhận xét từ này. Hãy thử đọc lại cả câu.',
    whole: 'Thử đọc lại cả từ. Chưa xác định được âm cụ thể cần luyện.',
    listenWord: 'Nghe từ', replay: 'Nghe câu mẫu', own: 'Nghe bản thu', pause: 'Dừng phát',
    credits: 'Giấy phép và nguồn mô hình',
  },
  en: {
    title: 'On-device pronunciation feedback',
    explain: 'The “Check pronunciation on this device” button does not upload your recording.',
    background: 'Pronunciada is loading in the background. The first download is about 75 MB.',
    manual: 'Pronunciada will load when you start a check (about 75 MB the first time).',
    stop: 'Stop loading', ready: 'Pronunciada has finished loading.',
    line: 'Choose one sentence from a built-in reading lesson to use this feature.',
    record: 'Record or choose an audio file above before checking.',
    action: 'Check pronunciation on this device', again: 'Check again', cancel: 'Cancel check',
    preparing: 'Checking your recording…', model: 'Downloading the model', checking: 'Checking the device cache…', cache: 'Reading the model on this device',
    cached: 'from cache', verifying: 'Verifying the model files…',
    engine: 'Starting the analysis engine…', engineHint: 'First use may require an additional 13 MB download.',
    scoring: 'Checking each sound…',
    cancelled: 'Check cancelled. Your recording is still here if you want to retry.',
    timeout: 'The check stalled. Check your connection and try again with this recording.',
    unclear: 'Could not score this recording. Read the selected sentence clearly and try again in a quiet place.',
    unavailable: 'The checker could not load or run on this device. Try again or listen back to your recording.',
    unsupported: 'This feature needs a supported browser on HTTPS or localhost. You can still listen to your recording.',
    duration: 'Use a recording of just this sentence, up to 30 seconds.',
    audio: 'Could not open the audio file. Try a different WAV recording.',
    note: '/…/ shows the target sounds, not the sounds you made. These are practice hints, not a grade.',
    matched: 'Matches', practice: 'Practise', uncertain: 'Unclear',
    summary: (practice, unclear) => practice ? practice + (practice === 1 ? ' word' : ' words') + ' to practise' :
      unclear ? unclear + (unclear === 1 ? ' unclear word' : ' unclear words') : 'All words match the target',
    choose: 'Choose a word to explore its sounds.', word: 'Word', next: 'Next practice word', focus: 'Practice word',
    sounds: 'Target sounds', first: 'First sound', last: 'Final sound', single: 'Only sound', middle: i => 'Sound ' + i,
    unclearSound: 'This sound was not clear enough to assess. Try saying the whole word again.',
    unclearWord: 'This word was not clear enough to assess. Try reading the sentence again.',
    whole: 'Practise the whole word. No specific sound was identified.',
    listenWord: 'Hear word', replay: 'Hear sentence', own: 'My recording', pause: 'Stop playback',
    credits: 'Model credits and licenses',
  },
}

function Progress({ progress, t, language }) {
  const { stage, loaded, total, cached, downloading } = progress
  const measured = stage === 'model' && total > 0
  const label = measured && loaded === total ? t.verifying :
    measured && !downloading ? (loaded ? t.cache : t.checking) : t[stage]
  const percent = measured ? Math.floor(100 * loaded / total) + '%' : undefined
  const mb = bytes => (bytes / 1e6).toLocaleString(language, { maximumFractionDigits: 1 })
  return <div className="pronunciationProgress">
    <div><strong role="status">{label}</strong>{measured && <b>{percent}</b>}</div>
    <progress aria-label={label} aria-valuetext={percent} max={measured ? total : 1} value={measured ? loaded : undefined} />
    {measured && <small>
      {mb(loaded)} / {mb(total)} MB{cached > 0 && ' · ' + mb(cached) + ' MB ' + t.cached}
    </small>}
    {stage === 'engine' && <small>{t.engineHint}</small>}
  </div>
}

function supportsLocalScoring() {
  return typeof window !== 'undefined' && window.location.protocol !== 'file:' &&
    window.isSecureContext && window.Worker && window.WebAssembly &&
    (window.OfflineAudioContext || window.webkitOfflineAudioContext)
}

export function usePronunciationWarmup(lines) {
  const [warmup] = useState(createPronunciationWarmup)
  const eligible = supportsLocalScoring() && lines?.some(line => supportedLines.has(line))
  useEffect(() => {
    if (eligible) return warmup.schedule()
  }, [warmup, eligible])
  return eligible ? warmup : null
}

function Warmup({ warmup, t, language }) {
  const progress = useSyncExternalStore(warmup.subscribe, warmup.getSnapshot)
  if (!progress) return null
  if (progress.stage === 'manual' || progress.stage === 'ready') return <small>{t[progress.stage]}</small>
  return <>
    <p>{t.background}</p>
    <Progress {...{ progress, t, language }} />
    <button type="button" className="keyLink" onClick={warmup.cancel}><X size={16} />{t.stop}</button>
  </>
}

const labels = { matched: 'matched', practice: 'practice', unclear: 'uncertain' }
function ToneIcon({ tone }) {
  const Icon = { matched: Check, practice: CircleAlert, unclear: CircleHelp }[tone]
  return <Icon aria-hidden="true" size={15} />
}
function soundPosition(t, i, count) {
  if (count === 1) return t.single
  if (i === 0) return t.first
  return i === count - 1 ? t.last : t.middle(i + 1)
}

function WordDetail({ word, total, t, language, readWord, playing, blocked }) {
  const { phones, practice, status, text } = word
  const [selected, select] = useState(practice[0] ?? phones.findIndex(p => p.status === 'unclear'))
  const phone = phones[selected]
  const hearing = playing === 'word-' + text
  const position = i => soundPosition(t, i, phones.length)
  return <div className="pronunciationDetail">
    <div className="pronunciationWord">
      <div>
        <small data-tone={status}>{t.word} {word.index + 1}/{total} · {t[labels[status]]}</small>
        <h5 lang="en">{text}</h5>
      </div>
      <button type="button" className="bordered" onClick={() => readWord(text)} disabled={blocked}>
        {hearing ? <Pause /> : <Volume2 />}{hearing ? t.pause : t.listenWord}
      </button>
    </div>
    <div className="pronunciationSounds" role="group" aria-label={t.sounds}>
      {phones.map((sound, i) => <button key={i} type="button" data-tone={sound.status}
        aria-pressed={selected === i} onClick={() => select(i)}
        aria-label={position(i) + ' /' + sound.ipa + '/ · ' + t[labels[sound.status]]}>
        <ToneIcon tone={sound.status} />/{sound.ipa}/
      </button>)}
    </div>
    <div className="pronunciationCue" aria-live="polite">
      {status === 'unclear' && phones.every(p => p.status === 'unclear') ? <p>{t.unclearWord}</p> :
        phone && <p><strong data-tone={phone.status}>{position(selected)} /{phone.ipa}/ · {t[labels[phone.status]]}</strong>
          {phone.status === 'unclear' ? t.unclearSound : pronunciationCue(phone.ipa, language)}
        </p>}
      {status === 'practice' && !practice.length && <p>{t.whole}</p>}
    </div>
  </div>
}

function Feedback({ words, t, language, blocked, replay, playOwn, playing, readWord, summary }) {
  const practice = words.filter(w => w.status === 'practice')
  const unclear = words.filter(w => w.status === 'unclear')
  const [index, select] = useState((practice[0] || unclear[0] || words[0]).index)
  const next = practice.find(w => w.index > index) || practice[0]
  const counts = { matched: words.length - practice.length - unclear.length, practice: practice.length, unclear: unclear.length }
  return <div className="pronunciationFeedback">
    <h4 tabIndex={-1} ref={summary} aria-live="polite">{t.summary(practice.length, unclear.length)}</h4>
    <div className="pronunciationLegend">{Object.entries(counts).map(([tone, count]) =>
      count > 0 && <span key={tone} data-tone={tone}><ToneIcon tone={tone} />{t[labels[tone]]} · {count}</span>
    )}</div>
    <small>{t.choose}</small>
    <div className="pronunciationSentence" role="group" aria-label={t.choose}>
      {words.map(word => {
        const i = word.practice[0]
        const hint = i == null ? '' : soundPosition(t, i, word.phones.length) + ' /' + word.phones[i].ipa + '/'
        return <button type="button" key={word.index} data-tone={word.status} aria-pressed={index === word.index}
          onClick={() => select(word.index)}
          aria-label={[word.text, t.word + ' ' + (word.index + 1), t[labels[word.status]], hint].filter(Boolean).join(' · ')}>
          <span lang="en">{word.status !== 'matched' && <ToneIcon tone={word.status} />}{word.text}{word.punctuation}</span>
          {hint && <span>{hint}{word.practice.length > 1 && ' +' + (word.practice.length - 1)}</span>}
        </button>
      })}
    </div>
    <WordDetail key={index} word={words[index]} total={words.length} {...{ t, language, blocked, playing, readWord }} />
    {next && next.index !== index && <button className="pronunciationNext" type="button" onClick={() => select(next.index)}>
      {practice.length === 1 ? t.focus : t.next}: <span lang="en">{next.text}</span><ChevronRight />
    </button>}
    <div className="pronunciationListen">
      <button type="button" className="bordered" onClick={replay} disabled={blocked}>
        {playing === 'reader' ? <Pause /> : <Volume2 />}{playing === 'reader' ? t.pause : t.replay}
      </button>
      <button type="button" className="bordered" onClick={playOwn} disabled={blocked}>
        {playing === 'me' ? <Pause /> : <Play />}{playing === 'me' ? t.pause : t.own}
      </button>
    </div>
    <small>{t.note}</small>
  </div>
}

export function PronunciationPanel({ warmup, text, clip, blocked, replay, playOwn, playing, readWord }) {
  const language = useUiLanguage()
  const t = copy[language] || copy.vi
  const supported = supportedLines.has(text)
  const control = useRef()
  const panel = useRef()
  const summary = useRef()
  const [state, setState] = useState(null)
  useEffect(() => () => control.current?.abort(), [clip, text])
  const result = state && state.url === clip?.url && state.text === text ? state.result : null
  const working = result?.status === 'working'
  const scored = result?.status === 'scored'

  useEffect(() => {
    const node = panel.current
    if (!result || !node) return
    const { top, bottom } = node.getBoundingClientRect()
    if (bottom > 0 && top < window.innerHeight) {
      if (scored && node.contains(document.activeElement)) summary.current?.focus({ preventScroll: true })
      node.scrollIntoView({ block: scored ? 'start' : 'nearest' })
    }
  }, [result?.status])

  async function check() {
    if (!supported || !clip || blocked || working) return
    warmup?.beforeCheck()
    const job = new AbortController()
    control.current = job
    const show = result => {
      if (!job.signal.aborted) setState({ url: clip.url, text, result })
    }
    // Imports and audio decoding happen before the worker's inactivity timer.
    // Abort the job so a late import cannot start scoring after a timeout.
    show({ status: 'working', progress: { stage: 'preparing' } })
    const setupTimer = setTimeout(() => {
      show({ status: 'timeout' })
      job.abort()
    }, 120_000)
    const endSetup = () => clearTimeout(setupTimer)
    job.signal.addEventListener('abort', endSetup, { once: true })
    const onProgress = progress => {
      endSetup()
      show({ status: 'working', progress })
    }
    try {
      const [{ scorePronunciation }, { default: targets }] = await Promise.all([
        import('./pronunciation-client.js'), import('./pronunciation-targets.json'),
      ])
      const target = targets[text]
      const result = await scorePronunciation(clip.blob, target, job.signal, onProgress)
      if (result.status !== 'scored') return show(result)
      const words = feedbackWords(target, result.words)
      show(words ? { status: 'scored', words } : { status: 'unclear' })
    } catch {
      show({ status: 'unavailable' })
    } finally {
      endSetup()
      job.signal.removeEventListener('abort', endSetup)
    }
  }

  function cancel() {
    control.current?.abort()
    warmup?.cancel()
    setState({ url: clip.url, text, result: { status: 'cancelled' } })
  }

  return <section ref={panel} className="pronunciationPanel" aria-label={t.title}>
    <h3><AudioLines size={19} />{t.title} <span>Beta</span></h3>
    {!supportsLocalScoring() ? <p>{t.unsupported}</p> : <>
      {!supported ? <p>{t.line}</p> : !scored && !working && <p>{t.explain}</p>}
      {supported && !clip && <p>{t.record}</p>}
      {warmup && !working && !scored && <Warmup {...{ warmup, t, language }} />}
      {working && <Progress {...{ t, language }} progress={result.progress} />}
      {result && !working && !scored && <p role="status">{t[result.status]}</p>}
      {scored && <Feedback {...{ t, language, blocked, playing, readWord, replay, playOwn, summary }} words={result.words} />}
      <div className="pronunciationActions">
        {supported && clip && <button className={working || scored ? 'bordered' : 'primary'}
          type="button" onClick={working ? cancel : check} disabled={!working && blocked}>
          {working ? <X /> : <AudioLines />}{working ? t.cancel : scored ? t.again : t.action}
        </button>}
        <a href={import.meta.env.BASE_URL + 'pronunciation-licenses.txt'} target="_blank" rel="noreferrer">{t.credits}</a>
      </div>
    </>}
  </section>
}
