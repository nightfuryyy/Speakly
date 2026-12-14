import React from 'react'
import { ExternalLink, FileAudio, RotateCcw } from 'lucide-react'
import './mic.css'

export function MicHelp({ message, onRetry }) {
  const apple =
    /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)
  const embedded = window.top !== window
  return (
    <section className="micHelp" role="alert">
      <strong>{message}</strong>
      {embedded && (
        <p>
          Khung xem trước có thể chặn micrô. Mở trang riêng trong Safari hoặc Chrome, rồi bấm Ghi âm và
          chọn Cho phép.
        </p>
      )}
      {apple ? (
        <p>
          Trong Safari, mở menu trang cạnh thanh địa chỉ → Cài đặt trang web → Micrô → Cho phép. Nếu cần,
          kiểm tra quyền micrô của trình duyệt trong Cài đặt iOS.
        </p>
      ) : (
        <p>
          Mở biểu tượng cạnh địa chỉ trang → Quyền của trang → Micrô → Cho phép. Kiểm tra cả quyền micrô
          của trình duyệt trong cài đặt hệ thống.
        </p>
      )}
      <div>
        <a href={location.href} target="_blank" rel="noopener noreferrer">
          <ExternalLink size={15} />
          Mở ở tab riêng
        </a>
        <button type="button" onClick={onRetry}>
          <RotateCcw size={15} />
          Thử lại micrô
        </button>
      </div>
      <p>
        Bạn cũng có thể ghi bằng ứng dụng Ghi âm rồi chọn <b>Dùng tệp ghi âm</b> bên dưới.
      </p>
    </section>
  )
}
export function FileRecording({ onPick, busy, limit }) {
  return (
    <div className="fileRecording">
      <label>
        <FileAudio size={16} />
        {busy ? 'Đang đọc tệp…' : 'Dùng tệp ghi âm'}
        <input
          type="file"
          aria-label="Dùng tệp ghi âm"
          disabled={busy}
          accept="audio/*,.m4a,.wav,.mp3,.webm"
          onChange={(e) => {
            const file = e.target.files?.[0]
            e.target.value = ''
            if (file) onPick(file)
          }}
        />
      </label>
      <small>Đọc trên máy · tối đa {limit} giây</small>
    </div>
  )
}
