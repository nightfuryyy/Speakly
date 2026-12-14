import React, { useState } from 'react'
import { Download, Upload } from 'lucide-react'
import { downloadBackup, readBackup, restoreBackup } from './backup'

export function DataBackup() {
  const [message, say] = useState('')
  const [error, fail] = useState(false)
  function save() {
    try {
      const count = downloadBackup()
      fail(false)
      say(count ? 'Đã tải bản sao lưu gồm ' + count + ' nhóm dữ liệu.' : 'Chưa có dữ liệu học để sao lưu.')
    } catch {
      fail(true)
      say('Không tạo được bản sao lưu.')
    }
  }
  async function restore(event) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return
    try {
      if (file.size > 20_000_000) throw Error('Tệp sao lưu quá lớn (tối đa 20 MB).')
      const entries = readBackup(await file.text())
      if (
        !window.confirm(
          'Khôi phục sẽ thay thế ' +
            entries.length +
            ' nhóm dữ liệu học hiện có trên trình duyệt này. Tiếp tục?',
        )
      )
        return
      restoreBackup(entries)
      location.reload()
    } catch (e) {
      fail(true)
      say(e instanceof SyntaxError ? 'Tệp sao lưu không đọc được.' : e.message)
    }
  }
  return (
    <section className="card detail dataBackup">
      <h2>Sao lưu dữ liệu học</h2>
      <p>
        Gồm chuỗi ngày, câu đã lưu, lịch ôn, flashcard, lỗi nghe chép, lộ trình 5 phút, bài đã hoàn tất
        và hồ sơ phỏng vấn. Không gồm API key và tệp phim đã nhập.
      </p>
      <div className="dataBackupActions">
        <button type="button" className="bordered" onClick={save}>
          <Download size={16} />
          Xuất toàn bộ
        </button>
        <label className="bordered">
          <Upload size={16} />
          Nhập bản sao lưu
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
