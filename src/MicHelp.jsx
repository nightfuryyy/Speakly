import { useUiText } from './UiLanguage.jsx'
import React from 'react'
import { ExternalLink, FileAudio, RotateCcw } from 'lucide-react'
import './mic.css'

// iOS browsers all report WebKit. Check the browser before giving Safari
// instructions, especially on iPads that use the Mac desktop user agent.
function microphoneHelp({ userAgent, platform, maxTouchPoints }) {
  const ios = /iPhone|iPad|iPod/.test(userAgent) ||
    (platform === 'MacIntel' && maxTouchPoints > 1)
  const safari = /Version\/[\d.]+.*Safari\//.test(userAgent) &&
    !/Chrom(?:e|ium)|CriOS|FxiOS|Edg|OPR|Android/.test(userAgent)
  if (safari) return ios
    ? 'Trong Safari, mở menu trang cạnh thanh địa chỉ → Cài đặt trang web → Micrô → Cho phép. Nếu cần, kiểm tra quyền micrô trong Cài đặt iOS.'
    : 'Trong Safari, mở Cài đặt cho trang web này → Micrô → Cho phép. Kiểm tra quyền của Safari trong cài đặt micrô của máy Mac.'
  if (ios) return 'Vào Cài đặt trên thiết bị, cho phép trình duyệt dùng micrô rồi mở lại Speakly và thử ghi âm.'
  if (/Firefox\//.test(userAgent))
    return 'Trong Firefox, bấm biểu tượng quyền cạnh thanh địa chỉ, xóa trạng thái chặn micrô rồi thử lại và chọn Cho phép.'
  return 'Bấm biểu tượng cạnh địa chỉ trang → Quyền của trang → Micrô → Cho phép. Kiểm tra cả quyền micrô của trình duyệt trong cài đặt hệ thống.'
}

export function MicHelp({ message, onRetry }) {
  const ui = useUiText()
  return (
    <section className="micHelp" role="alert">
      <strong>{ui(message)}</strong>
      {window.top !== window && (
        <p>{ui('Khung xem trước có thể chặn micrô. Mở Speakly ở tab riêng, bấm Ghi âm và chọn Cho phép.')}</p>
      )}
      <p>{ui(microphoneHelp(navigator))}</p>
      <div>
        <a href={location.href} target="_blank" rel="noopener noreferrer">
          <ExternalLink size={15} />
          {ui("Mở ở tab riêng")}
        </a>
        <button type="button" onClick={onRetry}>
          <RotateCcw size={15} />
          {ui("Thử lại micrô")}
        </button>
      </div>
      <p>{ui('Bạn cũng có thể thu bằng ứng dụng ghi âm rồi chọn “Dùng tệp ghi âm” bên dưới.')}</p>
    </section>
  )
}
export function FileRecording({ onPick, busy, limit }) {
  const ui = useUiText()
  return (
    <div className="fileRecording">
      <label>
        <FileAudio size={16} />
        {busy ? ui("Đang đọc tệp…") : ui("Dùng tệp ghi âm")}
        <input
          type="file"
          aria-label={ui("Dùng tệp ghi âm")}
          disabled={busy}
          accept="audio/*,.m4a,.wav,.mp3,.webm"
          onChange={(e) => {
            const file = e.target.files?.[0]
            e.target.value = ''
            if (file) onPick(file)
          }}
        />
      </label>
      <small>{ui("Xử lý trên máy · tối đa")} {limit} {ui("giây")}</small>
    </div>
  )
}
