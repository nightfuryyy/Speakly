import { useUiText } from './UiLanguage.jsx'
import { Select } from './Select.jsx'
import React, { useLayoutEffect, useState } from 'react'
import { Upload, Download, Plus, X, ChevronLeft } from 'lucide-react'
import { readKeys, formatEnv } from './env'
import { isSlot, nativeKeyValid } from './nativeKey.js'
const distinct = (a) => [...new Set(a.map((s) => s.trim()).filter(Boolean))]
export function KeySettings({ settings, save, back }) {
  const ui = useUiText()
  const [group, set] = useState(
    settings.pending || {
      orpheus: settings.orpheus,
      gemini:
        settings.provider === 'gemini' ? [settings.key, ...(settings.spares || [])].filter(Boolean) : [],
      groq: settings.groq || [],
    },
  )
  const [agree, check] = useState(false)
  const [status, say] = useState('')
  const [prefs, patch] = useState({
    voice: settings.pending?.gemini.length
      ? 'gemini'
      : settings.pending?.groq.length
        ? 'groq'
        : settings.voice || 'device',
    geminiVoice: settings.geminiVoice || 'Kore',
    groqVoice: settings.groqVoice || 'hannah',
    geminiSeparate: !!settings.geminiSeparate,
    groqSeparate: !!settings.groqSeparate,
    groqFallback: settings.groqFallback !== false,
    groqRecordingFallback: !!settings.groqRecordingFallback,
  })
  useLayoutEffect(() => {
    patch(old => ({ ...old, groqRecordingFallback: !!settings.groqRecordingFallback, recordingChoice: undefined }))
  }, [settings.groqRecordingFallback])
  const allGemini = distinct(group.gemini)
  const personalGemini = allGemini.some(key => !isSlot(key))
  const gemini = personalGemini ? allGemini.filter(key => !isSlot(key)) : allGemini
  const allGroq = distinct(group.groq)
  const personalGroq = allGroq.some(key => !isSlot(key))
  const groq = personalGroq ? allGroq.filter(key => !isSlot(key)) : allGroq
  // The edited list may still display a managed slot; Orpheus must use an
  // index in the effective list, not the original mixed draft.
  const orpheus = groq.indexOf(allGroq[(group.orpheus || 0) - 1]) + 1
  const managed = [...gemini, ...groq].some(isSlot)
  const invalid = gemini.some(key => !nativeKeyValid('gemini', key, true)) ||
    groq.some(key => !nativeKeyValid('groq', key, true))
  const missing = !gemini.length && !groq.length
  const update = (pool) => {
    set(pool)
    check(false)
    say('')
  }
  async function read(e) {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file) return
    try {
      if (file.size > 64000) throw Error()
      const keys = readKeys(await file.text())
      if (!keys.gemini.length && !keys.groq.length) throw Error()
      update(keys)
      patch({
        ...prefs,
        voice: keys.gemini.length ? 'gemini' : 'groq',
        geminiSeparate: false,
        groqSeparate: false,
      })
      say(ui('Đã đọc tệp. Xác nhận gói miễn phí trước khi sử dụng.'))
    } catch {
      say(ui('Không đọc được khóa. Chọn tệp đã tải từ Speakly hoặc nhập từng khóa bên dưới.'))
    }
  }
  function download() {
    const link = document.createElement('a')
    const url = URL.createObjectURL(
      new Blob([formatEnv({ gemini, groq, orpheus })], { type: 'text/plain' }),
    )
    link.href = url
    link.download = 'Speakly-keys.txt'
    link.click()
    setTimeout(() => URL.revokeObjectURL(url), 2000)
  }
  function apply() {
    if (invalid || missing || !agree) return
    const preserveTextProvider = !gemini.length && ['router', 'compatible'].includes(settings.provider)
    save({
      ...settings,
      ...prefs,
      orpheus,
      provider: preserveTextProvider ? settings.provider : 'gemini',
      automatic: (gemini.length ? isSlot(gemini[0]) : !preserveTextProvider && managed),
      key: preserveTextProvider ? settings.key : gemini[0] || '',
      spares: gemini.slice(1),
      confirmed: preserveTextProvider ? settings.confirmed : !!gemini.length,
      available: undefined,
      groq,
      groqConfirmed: !!groq.length,
      voice:
        (prefs.voice === 'gemini' && !gemini.length) || (prefs.voice === 'groq' && !groq.length)
          ? 'device'
          : prefs.voice,
    })
  }
  return (
    <div className="settings keys">
      <button type="button" className="keyLink" onClick={back}>
        <ChevronLeft size={16} />
        {ui("Cài đặt AI")}
      </button>
      <h3>{ui("Giọng đọc và API key")}</h3>
      <p>
        {ui("Nạp tệp khóa của bạn hoặc thêm từng khóa. Tệp tải về hiển thị toàn bộ khóa, hãy cất riêng.")}
      </p>
      <div className="row">
        <label className="bordered loadEnv">
          <Upload size={16} />
          {ui("Nạp tệp khóa")}
          <input aria-label={ui("Nạp tệp khóa")} type="file" onChange={read} />
        </label>
        <button
          type="button"
          className="bordered"
          onClick={download}
          disabled={managed || missing || invalid}
        >
          <Download size={16} />
          {ui("Tải tệp khóa")}
        </button>
      </div>
      {settings.geminiRender && !personalGemini && <p><strong>{ui("Gemini qua Render Singapore")}</strong> · {ui("Quản lý khóa Gemini trong Environment của Render. Không cần dán khóa vào Speakly.")}</p>}
      {personalGemini && <p>{ui('Key riêng gửi thẳng từ trình duyệt đến Google, không qua Render. Google có thể giới hạn theo vùng hoặc yêu cầu gói phù hợp. Chỉ dùng key riêng được giới hạn quyền; tiện ích trình duyệt và mã của trang có thể truy cập key đang nhập.')}</p>}
      {personalGroq && <p>{ui('Key Groq riêng gọi thẳng từ trình duyệt. Speakly không dùng key Groq máy chủ khi bạn thêm key Groq riêng.')}</p>}
      {managed && (
        <small>
          {ui("Khóa trên máy chủ đã sẵn sàng. Bản xem trước không xuất các khóa này. Nạp tệp khóa khác để thay cả bộ.")}
          {personalGemini && ' ' + ui('Nếu nhập key Gemini riêng, Speakly chỉ dùng các key Gemini riêng bạn đã nhập.')}
        </small>
      )}
      {status && <small role="status">{status}</small>}
      {['gemini', 'groq'].map((name, i) => {
        const title = i ? 'Groq' : 'Gemini',
          list = group[name]
        const replace = (arr) =>
          update({
            ...group,
            [name]: arr,
            orpheus: i ? distinct(arr).indexOf(allGroq[group.orpheus - 1]) + 1 : group.orpheus,
          })
        return (
          <details className="keyList" key={name}>
            <summary>
              {title} · {i ? groq.length : gemini.length} key
            </summary>
            {list.map((key, n) => (
              <div key={n} className="row">
                <input
                  aria-label={title + ' key ' + (n + 1)}
                  type="password"
                  autoComplete="off"
                  readOnly={isSlot(key)}
                  value={isSlot(key) ? '••••••••' : key}
                  onChange={(e) => {
                    const raw = e.target.value.trim()
                    if (!isSlot(raw)) replace(list.map((s, j) => (j === n ? raw : s)))
                  }}
                />
                <button
                  type="button"
                  aria-label={ui('Xóa {provider} key {index}', { provider: title, index: n + 1 })}
                  onClick={() => replace(list.filter((_, j) => n !== j))}
                >
                  <X size={18} />
                </button>
              </div>
            ))}
            <button type="button" className="keyLink" onClick={() => replace([...list, ''])}>
              <Plus size={15} />
              {ui('Thêm key {provider}', { provider: title })}
            </button>
            {i === 1 && groq.length > 0 && (
              <label>
                {ui("Key dùng cho Orpheus")}
                <Select
                  value={orpheus}
                  onChange={(e) => set({ ...group, orpheus: allGroq.indexOf(groq[+e.target.value - 1]) + 1 })}
                >
                  <option value={0}>{ui("Thay phiên tất cả key Groq")}</option>
                  {groq.map((_, j) => (
                    <option key={j} value={j + 1}>
                      {ui('Chỉ key số {index}', { index: j + 1 })}
                    </option>
                  ))}
                </Select>
              </label>
            )}
            {list.length > 1 && (
              <label className="agree">
                <input
                  type="checkbox"
                  checked={prefs[name + 'Separate']}
                  onChange={(e) => patch({ ...prefs, [name + 'Separate']: e.target.checked })}
                />
                {ui(i
                  ? 'Các key thuộc tổ chức độc lập. Cho phép thử thêm một key khi gặp 429.'
                  : 'Các key thuộc dự án độc lập. Cho phép thử thêm một key khi gặp 429.')}
              </label>
            )}
          </details>
        )
      })}
      {orpheus > 0 && (
        <small>{ui('Orpheus chỉ dùng key số {index}. Chép lời dùng Gemini.', { index: orpheus })}</small>
      )}
      <small>
        {ui("Key thay phiên theo lượt. Hạn mức dùng chung theo dự án Gemini hoặc tổ chức Groq. Khi gặp 429, cả nhóm chờ theo phản hồi của dịch vụ.")}
      </small>
      {!!gemini.length && !!groq.length && (
        <label className="agree">
          <input
            type="checkbox"
            checked={prefs.groqFallback}
            onChange={(e) => patch({ ...prefs, groqFallback: e.target.checked })}
          />
          {ui('Dùng Groq dự phòng cho văn bản khi Gemini bận hoặc hết lượt. Gửi câu trả lời, bản chép lời và ngữ cảnh nếu có.')}
        </label>
      )}
      {!!gemini.length && !!groq.length && (
        <label className="agree">
          <input type="checkbox" checked={!settings.groqRecorded && prefs.groqRecordingFallback}
            disabled={!!settings.groqRecorded}
            onChange={(e) => patch({ ...prefs, groqRecordingFallback: e.target.checked, recordingChoice: e.target.checked })} />
          {ui('Tự chuyển bản ghi sang Groq khi Gemini lỗi. Groq có thể chép lời và nhận xét văn bản kèm ngữ cảnh. Nếu lỗi, hệ thống sẽ thử lại sau ít nhất 5 giây rồi thử Gemini thêm một lần cuối.')}
        </label>
      )}
      <label>
        {ui("Giọng đọc mặc định")}
        <Select value={prefs.voice} onChange={(e) => patch({ ...prefs, voice: e.target.value })}>
          <option value="device">{ui("Bản thu sẵn / giọng thiết bị")}</option>
          <option disabled={!gemini.length} value="gemini">
            Gemini 3.8 Flash-Lite TTS
          </option>
          <option disabled={!groq.length} value="groq">
            Groq Orpheus
          </option>
        </Select>
      </label>
      {prefs.voice !== 'device' && (
        <label>
          {ui("Tên giọng đọc")}
          <Select
            value={prefs[prefs.voice + 'Voice']}
            onChange={(e) => patch({ ...prefs, [prefs.voice + 'Voice']: e.target.value })}
          >
            {(prefs.voice === 'groq' ? ['hannah', 'troy', 'austin'] : ['Kore', 'Puck', 'Aoede']).map(
              (v) => (
                <option key={v}>{v}</option>
              ),
            )}
          </Select>
        </label>
      )}
      {groq.length > 0 && (
        <small>
          {ui("Orpheus cần quản trị viên")}{' '}
          <a
            href="https://console.groq.com/playground?model=canopylabs%2Forpheus-v1-english"
            target="_blank"
            rel="noreferrer"
          >
            {ui("chấp nhận điều khoản")}
          </a>{' '}
          {ui("cho từng tổ chức Groq.")}
        </small>
      )}
      <small>
        {ui("Giọng AI gửi văn bản đến dịch vụ khi phát. Chỉ gửi âm thanh khi bạn chọn chép lời hoặc nhận xét. Xóa khóa trong ứng dụng không xóa tệp khóa trên thiết bị.")}
      </small>
      {invalid && <small role="alert">{ui("Kiểm tra lại định dạng và nhà cung cấp của từng key.")}</small>}
      <label className="agree">
        <input type="checkbox" checked={agree} onChange={(e) => check(e.target.checked)} />
        {ui("Tôi đã kiểm tra các key dùng gói miễn phí và chưa bật thanh toán.")}
      </label>
      <button type="button" className="primary" disabled={missing || invalid || !agree} onClick={apply}>
        {ui("Dùng cấu hình này")}
      </button>
    </div>
  )
}
