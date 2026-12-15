import { useUiText } from './UiLanguage.jsx'
import React, { useState } from 'react'
import { Upload, Download, Plus, X, ChevronLeft } from 'lucide-react'
import { readKeys, formatEnv } from './env'
import { isSlot } from './provider'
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
  })
  const gemini = distinct(group.gemini),
    groq = distinct(group.groq)
  const managed = [...gemini, ...groq].some(isSlot)
  const invalid =
    gemini.some((k) => !isSlot(k) && !/^(AQ\.|AIza)[\w.-]+$/.test(k)) ||
    groq.some((k) => !isSlot(k) && !/^gsk_[\w-]+$/.test(k))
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
      say(ui('Không đọc được key. Dùng GEMINI_API_KEY_1 hoặc GROQ_API_KEY_1 trong tệp .env.'))
    }
  }
  function download() {
    const link = document.createElement('a')
    const url = URL.createObjectURL(
      new Blob([formatEnv({ gemini, groq, orpheus: group.orpheus })], { type: 'text/plain' }),
    )
    link.href = url
    link.download = '.env'
    link.click()
    setTimeout(() => URL.revokeObjectURL(url), 2000)
  }
  function apply() {
    if (invalid || missing || !agree) return
    const router = !gemini.length && settings.provider === 'router'
    save({
      ...settings,
      ...prefs,
      orpheus: group.orpheus,
      provider: router ? 'router' : 'gemini',
      automatic: managed,
      key: router ? settings.key : gemini[0] || '',
      spares: gemini.slice(1),
      confirmed: !!gemini.length,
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
        {ui("Nạp tệp .env hoặc thêm từng key. Chỉ nạp tệp cá nhân. Tệp tải về chứa key dạng văn bản, hãy cất riêng.")}
      </p>
      <div className="row">
        <label className="bordered loadEnv">
          <Upload size={16} />
          {ui("Nạp .env")}
          <input aria-label={ui("Nạp .env")} type="file" onChange={read} />
        </label>
        <button
          type="button"
          className="bordered"
          onClick={download}
          disabled={managed || missing || invalid}
        >
          <Download size={16} />
          {ui("Tải .env")}
        </button>
      </div>
      {settings.geminiRender && <p><strong>{ui("Gemini qua Render Singapore")}</strong> · {ui("Quản lý khóa Gemini trong Environment của Render. Không cần dán khóa vào Speakly.")}</p>}
      {managed && (
        <small>
          {ui("Key .env trên máy chủ đã sẵn sàng. Bản xem trước chỉ dùng key qua máy chủ và không xuất key này. Nạp .env khác nếu muốn thay cả bộ.")}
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
            orpheus: i ? distinct(arr).indexOf(groq[group.orpheus - 1]) + 1 : group.orpheus,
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
                  onChange={(e) => replace(list.map((s, j) => (j === n ? e.target.value.trim() : s)))}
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
                <select
                  value={group.orpheus || 0}
                  onChange={(e) => set({ ...group, orpheus: +e.target.value })}
                >
                  <option value={0}>{ui("Thay phiên tất cả key Groq")}</option>
                  {groq.map((_, j) => (
                    <option key={j} value={j + 1}>
                      {ui('Chỉ key số {index}', { index: j + 1 })}
                    </option>
                  ))}
                </select>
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
      {group.orpheus > 0 && (
        <small>{ui('Orpheus chỉ dùng key số {index}. Chép lời dùng Gemini.', { index: group.orpheus })}</small>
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
          {ui('Dùng Groq dự phòng khi Gemini bận hoặc hết lượt. Groq chỉ nhận văn bản, gồm bản chép lời và bối cảnh phỏng vấn nếu có.')}
        </label>
      )}
      <label>
        {ui("Giọng đọc mặc định")}
        <select value={prefs.voice} onChange={(e) => patch({ ...prefs, voice: e.target.value })}>
          <option value="device">{ui("Bản thu sẵn / giọng thiết bị")}</option>
          <option disabled={!gemini.length} value="gemini">
            Gemini 3.8 Flash-Lite TTS
          </option>
          <option disabled={!groq.length} value="groq">
            Groq Orpheus
          </option>
        </select>
      </label>
      {prefs.voice !== 'device' && (
        <label>
          {ui("Người đọc")}
          <select
            value={prefs[prefs.voice + 'Voice']}
            onChange={(e) => patch({ ...prefs, [prefs.voice + 'Voice']: e.target.value })}
          >
            {(prefs.voice === 'groq' ? ['hannah', 'troy', 'austin'] : ['Kore', 'Puck', 'Aoede']).map(
              (v) => (
                <option key={v}>{v}</option>
              ),
            )}
          </select>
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
        {ui("Giọng AI gửi văn bản đến dịch vụ khi phát. Gemini nhận bản ghi khi chép lời hoặc nhận xét. Chế độ Live gửi tiếng nói trong lúc ghi. Key lưu trong phiên. Tệp trên máy vẫn còn khi xóa key trong app.")}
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
