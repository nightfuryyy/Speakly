import React from 'react'
import { useUiText } from './UiLanguage.jsx'
import { IELTS_CEFR_SOURCE } from './cefrLabel.js'

export function IeltsLevelGuide({ id }) {
  const ui = useUiText()
  return (
    <small id={id} className="ieltsLevelGuide">
      {ui('Mốc IELTS chỉ để tham khảo khi chọn bài, không phải điểm của bạn. A2 chưa có mốc IELTS tương ứng trong bảng.')}{' '}
      <a href={IELTS_CEFR_SOURCE} target="_blank" rel="noopener noreferrer">{ui('Bảng đối chiếu của IELTS')}</a>
    </small>
  )
}
