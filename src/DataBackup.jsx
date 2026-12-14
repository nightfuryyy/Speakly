import { useUiText } from './UiLanguage.jsx'
import React, { useState } from 'react'
import { Download, Upload } from 'lucide-react'
import { downloadBackup, readBackup, restoreBackup } from './backup'

const groupNames = {
  'speakly-stats': 'Tiến độ',
  'speakly-stars': 'Câu đã lưu',
  'speakly-rate': 'Tốc độ nghe',
  'speakly-dictation': 'Điểm nghe chép',
  'speakly-dictation-mistakes': 'Lỗi nghe chép',
  'speakly-review': 'Lịch ôn câu',
  'speakly-five-minute': 'Lộ trình 5 phút',
  'speakly-drills': 'Bài đã hoàn tất',
  'speakly-library-filters': 'Bộ lọc kho bài',
  'speakly-flashcards': 'Flashcard',
  'speakly-interview-profile': 'Hồ sơ phỏng vấn',
}

export function DataBackup() {
  const ui = useUiText()
  const [message, say] = useState('')
  const [error, fail] = useState(false)
  const [includeProfile, setIncludeProfile] = useState(false)

  function save() {
    try {
      const { count, skipped } = downloadBackup({ includeProfile })
      const summary = count
        ? ui('Đã tải bản sao lưu gồm {count} nhóm dữ liệu.', { count })
        : ui('Chưa có dữ liệu học hợp lệ để sao lưu.')
      const warning = skipped.length
        ? ' ' + ui('Đã bỏ qua dữ liệu không đọc được ({groups}).', { groups: skipped.map((key) => ui(groupNames[key])).join(', ') })
        : ''
      fail(Boolean(skipped.length))
      say(summary + warning)
    } catch {
      fail(true)
      say(ui('Không tạo được bản sao lưu.'))
    }
  }

  async function restore(event) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return
    try {
      if (file.size > 20_000_000) throw Error(ui('Tệp sao lưu quá lớn (tối đa 20 MB).'))
      const options = { includeProfile }
      const entries = readBackup(await file.text(), options)
      if (
        !window.confirm(
          ui('Khôi phục sẽ thay thế {count} nhóm dữ liệu học hiện có trên trình duyệt này. Tiếp tục?', {
            count: entries.length,
          }),
        )
      )
        return
      restoreBackup(entries, options)
      location.reload()
    } catch (e) {
      fail(true)
      const invalid = /^Dữ liệu không hợp lệ trong nhóm (.+)\.$/.exec(e.message)
      say(invalid
        ? ui('Dữ liệu không hợp lệ trong nhóm {group}.', { group: ui(groupNames[invalid[1]] || invalid[1]) })
        : ui(e instanceof SyntaxError ? 'Tệp sao lưu không đọc được.' : e.message))
    }
  }

  return (
    <section className="card detail dataBackup">
      <h2>{ui("Sao lưu dữ liệu học")}</h2>
      <p>
        {ui("Gồm chuỗi ngày, câu đã lưu, lịch ôn, flashcard, lỗi nghe chép, lộ trình 5 phút, bài đã hoàn tất và bộ lọc kho bài. Không gồm API key, cài đặt AI và tệp phim đã nhập.")}
      </p>
      <label className="agree">
        <input
          type="checkbox"
          checked={includeProfile}
          onChange={(event) => setIncludeProfile(event.target.checked)}
        />
        {ui("Xuất hoặc khôi phục kèm hồ sơ phỏng vấn cá nhân")}
      </label>
      <div className="dataBackupActions">
        <button type="button" className="bordered" onClick={save}>
          <Download size={16} />
          {ui("Xuất toàn bộ")}
        </button>
        <label className="bordered">
          <Upload size={16} />
          {ui("Nhập bản sao lưu")}
          <input type="file" accept="application/json,.json" onChange={restore} />
        </label>
      </div>
      {message && (
        <p role={error ? 'alert' : 'status'} className={error ? 'error' : 'dataBackupNote'}>
          {message}
        </p>
      )}
    </section>
  )
}
