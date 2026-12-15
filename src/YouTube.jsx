import { useUiText } from './UiLanguage.jsx'
import { practiceId } from './libraryStore'
import React, { useState, useEffect, useRef } from 'react'
import { ExternalLink, LoaderCircle, Repeat, Play, ChevronDown, Pause } from 'lucide-react'
import { clock } from './subtitles'
import { videoLink, transcript, generateSubs, fetchNativeCaptions } from './youtube'

export function YouTubeImport({ onImport, settings, config, AISettings }) {
  const ui = useUiText()
  const [persist, keep] = useState(false)
  const [title, name] = useState('')
  const [url, change] = useState('')
  const [start, setStart] = useState(0)
  const [fullCaptions, setFullCaptions] = useState(true)
  const nativeAvailable = settings.geminiRender || location.hostname === 'speakly-redesign.vigilanthibiscus32.chatgpt.site'
  const [source, selectSource] = useState(nativeAvailable ? 'native' : 'gemini')
  const native = source === 'native'
  const auto = source === 'gemini'
  const manual = source === 'manual'
  const [pasted, paste] = useState('')
  const [file, attach] = useState(null)
  const [error, fail] = useState('')
  const [busy, wait] = useState(false)
  const [setup, configure] = useState(false)
  const controller = useRef()
  useEffect(() => () => controller.current?.abort(), [])
  const ready = settings.provider === 'gemini' && settings.confirmed && settings.key
  async function submit(e) {
    e.preventDefault()
    fail('')
    const video = videoLink(url)
    if (!video) {
      fail('Link không hợp lệ. Hãy dùng đường dẫn youtube.com hoặc youtu.be.')
      return
    }
    if (auto && !ready) {
      configure(true)
      return
    }
    const request = new AbortController()
    controller.current = request
    wait(true)
    const timer = setTimeout(() => request.abort(), 75000)
    try {
      if (manual && file?.size > 5000000) throw Error('Phụ đề cần nhỏ hơn 5 MB.')
      const cues = native
        ? await fetchNativeCaptions(video, fullCaptions ? 0 : +start, request.signal, fullCaptions)
        : auto
        ? await generateSubs(settings, video, +start, request.signal)
        : transcript(file ? await file.text() : pasted)
      const id = await practiceId(['youtube', video.id], cues)
      if (!request.signal.aborted)
        onImport(
          {
            youtube: video.id,
            id,
            title: title.trim() || 'YouTube · ' + video.id,
            cues,
            generated: auto,
            ...(native ? { captionSource: 'supadata', fullCaptions } : {}),
          },
          persist,
        )
    } catch (err) {
      fail(
        err.name === 'AbortError'
          ? 'Đã hết thời gian chờ. Hãy thử nhập phụ đề thủ công.'
          : err instanceof TypeError || err instanceof SyntaxError
            ? 'Chưa lấy được lời thoại. Kiểm tra kết nối hoặc dán phụ đề.'
            : err.message,
      )
    } finally {
      clearTimeout(timer)
      wait(false)
    }
  }
  if (setup)
    return (
      <>
        <button className="backSource" onClick={() => configure(false)}>
          {ui("← Quay lại video")}
        </button>
        <AISettings
          settings={settings}
          save={(s) => {
            config(s)
            configure(false)
          }}
        />
      </>
    )
  return (
    <form className="settings ytForm" onSubmit={submit}>
      <label>
        {ui("Link YouTube")}
        <input
          required
          disabled={busy}
          placeholder="https://youtu.be/…"
          value={url}
          onChange={(e) => {
            change(e.target.value)
            setStart(videoLink(e.target.value)?.start || 0)
            fail('')
          }}
          autoCapitalize="none"
        />
      </label>
      {!url && (
        <button
          type="button"
          className="keyLink"
          disabled={busy}
          onClick={() => {
            change('https://www.youtube.com/watch?v=5MuIMqhT8DM')
            setStart(0)
            fail('')
          }}
        >
          {ui("Thử bài TED · Sleep Is Your Superpower")}
        </button>
      )}
      <div className="switch">
        {[
          ...(nativeAvailable ? [['native', 'Lấy phụ đề có sẵn']] : []),
          ['gemini', 'Tự tạo với Gemini'],
          ['manual', 'Nhập phụ đề'],
        ].map(([mode, label]) => (
          <button
            key={label}
            type="button"
            disabled={busy}
            className={source === mode ? 'selected' : ''}
            onClick={() => {
              selectSource(mode)
              fail('')
            }}
          >
            {ui(label)}
          </button>
        ))}
      </div>
      {!manual ? (
        <>
          {native && <label><span>{ui('Lấy phụ đề toàn bộ video')}</span>
            <input type="checkbox" disabled={busy} checked={fullCaptions}
              onChange={(e) => setFullCaptions(e.target.checked)} />
          </label>}
          {(!native || !fullCaptions) && <label>
            {ui("Bắt đầu từ giây")}
            <input
              type="number"
              disabled={busy}
              min="0"
              max="604800"
              step="1"
              required
              value={start}
              onChange={(e) => setStart(e.target.value)}
            />
          </label>}
          <p>
            {native && fullCaptions ? ui('Dùng phụ đề tiếng Anh có sẵn của toàn bộ video. Không yêu cầu AI chép lại.') : native
              ? ui('Lấy tối đa 2 phút phụ đề tiếng Anh có sẵn, từ {time}. Không yêu cầu AI chép lại.', { time: clock(+start) })
              : ui('Gửi link công khai cho Gemini để chép tối đa 2 phút, từ {time}. Lời thoại và mốc do AI tạo có thể sai. Dùng key Free Tier chưa bật thanh toán.', { time: clock(+start) })}
          </p>
        </>
      ) : (
        <>
          <label>
            {ui("Dán bản chép lời có mốc thời gian")}
            <textarea
              value={pasted}
              disabled={!!file}
              maxLength={500000}
              onChange={(e) => paste(e.target.value)}
              placeholder={'0:05  What can I do for you?\n0:09  Could I sit down?'}
            />
          </label>
          <label>
            {ui("Hoặc chọn tệp SRT / VTT")}
            <input type="file" accept=".srt,.vtt,.txt" onChange={(e) => attach(e.target.files[0])} />
          </label>
          <p>
            {ui("Trong phần mô tả video, chọn “Hiện bản chép lời” và sao chép kèm mốc thời gian. Không cần API key.")}
          </p>
        </>
      )}
      <label className="agree">
        <input type="checkbox" checked={persist} onChange={(e) => keep(e.target.checked)} />
        {ui("Lưu vào thư viện trên thiết bị")}
      </label>
      {persist && (
        <label>
          {ui("Tên trong thư viện")}
          <input
            value={title}
            maxLength={120}
            placeholder={ui("Tên video hoặc tập phim")}
            onChange={(e) => name(e.target.value)}
          />
        </label>
      )}
      <p className="note">
        {ui("YouTube phát video qua trình nhúng. Hãy chọn video cho phép nhúng và tắt CC khi nghe chép. Khi lưu, trình duyệt giữ mã video và phụ đề.")}
      </p>
      {error && (
        <div role="alert" className="error">
          {ui(error)}
        </div>
      )}
      <button className="primary" disabled={busy || (manual && !file && !pasted.trim())}>
        {busy ? (
          <>
            <LoaderCircle className="spin" />
            {ui(native ? "Đang lấy phụ đề…" : "Đang tạo phụ đề…")}
          </>
        ) : native ? (
          ui("Lấy phụ đề tiếng Anh")
        ) : auto ? (
          ready ? (
            ui("Tạo bài với Gemini")
          ) : (
            ui("Cài đặt Gemini")
          )
        ) : (
          ui("Dùng bản chép lời")
        )}
      </button>
    </form>
  )
}

let loading
function iframeAPI() {
  if (window.YT?.Player) return Promise.resolve(window.YT)
  if (!loading)
    loading = new Promise((resolve, reject) => {
      const script = document.createElement('script')
      const timeout = setTimeout(failed, 15000)
      function failed() {
        clearTimeout(timeout)
        loading = null
        script.remove()
        reject(Error())
      }
      window.onYouTubeIframeAPIReady = () => {
        clearTimeout(timeout)
        resolve(window.YT)
      }
      script.src = 'https://www.youtube.com/iframe_api'
      script.onerror = failed
      document.head.append(script)
    })
  return loading
}

const playerUnavailable = 'Chưa kết nối được với trình phát YouTube. Kiểm tra kết nối rồi thử lại.'
const playerErrors = {
  2: 'YouTube không nhận diện được video này. Kiểm tra lại đường dẫn.',
  5: 'Trình duyệt chưa phát được video này. Hãy thử mở trực tiếp trên YouTube.',
  100: 'Video đã bị xóa hoặc đặt ở chế độ riêng tư.',
  101: 'Chủ video không cho phép phát trong ứng dụng khác. Bạn có thể mở video trên YouTube.',
  150: 'Chủ video không cho phép phát trong ứng dụng khác. Bạn có thể mở video trên YouTube.',
  153: 'YouTube không xác thực được trang đang nhúng video. Hãy mở Speakly qua địa chỉ web hoặc xem trực tiếp trên YouTube.',
}

export function YouTubePlayer({ id, from, to, rate, setRate, disabled = false, off }) {
  const ui = useUiText()
  const mount = useRef(),
    player = useRef()
  const [ready, setReady] = useState(false)
  const [error, fail] = useState('')
  const [playing, play] = useState(false)
  const [loop, repeat] = useState(false)
  const [attempt, retry] = useState(0)
  const params = useRef()
  params.current = { videoId: id, startSeconds: Math.max(0, from), endSeconds: to }
  const loopRef = useRef(false)
  loopRef.current = loop
  const locked = useRef()
  locked.current = disabled
  useEffect(() => {
    let closed = false
    setReady(false)
    fail('')
    play(false)
    const timer = setTimeout(() => {
      if (!closed) fail(playerUnavailable)
    }, 22000)
    iframeAPI()
      .then((yt) => {
        if (closed) return
        const child = document.createElement('div')
        mount.current.replaceChildren(child)
        const instance = new yt.Player(child, {
          width: '100%',
          height: '100%',
          videoId: id,
          playerVars: {
            playsinline: 1,
            rel: 0,
            autoplay: 0,
            start: Math.floor(params.current.startSeconds),
            end: Math.ceil(params.current.endSeconds),
            ...(location.protocol.startsWith('http') ? { origin: location.origin } : {}),
          },
          events: {
            onReady: ({ target }) => {
              if (!closed) {
                clearTimeout(timer)
                player.current = target
                setReady(true)
                fail((message) => (message === playerUnavailable ? '' : message))
              }
            },
            onStateChange: ({ data, target }) => {
              if (!closed) {
                if (data === 1) {
                  if (locked.current) target.pauseVideo()
                  else off?.()
                }
                play(data === 1)
                if (data === 0 && loopRef.current && !locked.current) target.loadVideoById(params.current)
              }
            },
            onError: ({ data }) => {
              if (!closed) {
                clearTimeout(timer)
                play(false)
                fail(playerErrors[data] || 'Chưa phát được video. Bạn có thể mở video trên YouTube.')
              }
            },
          },
        })
        player.current = instance
      })
      .catch(() => {
        if (!closed) {
          clearTimeout(timer)
          fail(playerUnavailable)
        }
      })
    return () => {
      closed = true
      clearTimeout(timer)
      player.current?.destroy?.()
      player.current = null
    }
  }, [id, attempt])
  useEffect(() => {
    if (!ready) return
    player.current?.cueVideoById(params.current)
    play(false)
  }, [ready, from, to])
  useEffect(() => {
    if (ready) player.current?.setPlaybackRate(rate)
  }, [ready, rate, playing])
  useEffect(() => {
    if (disabled && ready) player.current?.pauseVideo()
  }, [disabled, ready])
  useEffect(() => {
    if (!playing || disabled) return
    const tick = setInterval(() => {
      const p = player.current
      if (!p) return
      const now = p.getCurrentTime()
      // The player owns the exact end. This fallback only acts on an overrun.
      if (now >= to + 0.09) {
        if (loop) p.loadVideoById(params.current)
        else p.pauseVideo()
      }
    }, 40)
    return () => clearInterval(tick)
  }, [from, to, playing, loop, disabled])
  function start() {
    const p = player.current
    if (!p || !ready) return
    if (playing) p.pauseVideo()
    else {
      off?.()
      // seekTo clears the iframe API's endSeconds, even after cueVideoById.
      p.loadVideoById(params.current)
    }
  }
  return (
    <div className="youtube">
      <div className="frame" ref={mount} />
      {error ? (
        <div role="alert" className="ytError">
          {error}{' '}
          <button type="button" onClick={() => retry((x) => x + 1)}>
            {ui("Thử lại")}
          </button>
        </div>
      ) : (
        <div className="tools">
          <button className="sample" disabled={!ready || disabled} onClick={start}>
            {playing ? <Pause /> : <Play />}
            {playing ? ui("Dừng phát") : ui("Phát đoạn")}
          </button>
          <label className="rate">
            {rate}x<ChevronDown size={14} />
            <select aria-label={ui("Tốc độ nghe")} value={rate} onChange={(e) => setRate(+e.target.value)}>
              {[0.5, 0.75, 1, 1.25].map((v) => (
                <option value={v} key={v}>
                  {v}x
                </option>
              ))}
            </select>
          </label>
          <button
            className="bordered mini"
            disabled={disabled}
            aria-pressed={loop}
            aria-label={ui("Lặp lại")}
            onClick={() => repeat(!loop)}
          >
            <Repeat />
          </button>
        </div>
      )}
      <a
        href={'https://www.youtube.com/watch?v=' + id + '&t=' + Math.floor(Math.max(0, from)) + 's'}
        target="_blank"
        rel="noreferrer"
      >
        {clock(from)} – {clock(to)} {ui("· Mở YouTube")} <ExternalLink size={13} />
      </a>
    </div>
  )
}
