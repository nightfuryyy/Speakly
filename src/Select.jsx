import React from 'react'
import { ChevronDown } from 'lucide-react'
import './select.css'

// Keep the real native control, keyboard navigation and platform picker.
// The SVG is always decorative; the entire visible field is still clickable.
export function Select({ children, compactLabel, wrapperClassName = '', ...props }) {
  return (
    <span className={('selectControl ' + wrapperClassName).trim()}>
      <select {...props}>{children}</select>
      {compactLabel && <span aria-hidden="true">{compactLabel}</span>}
      <ChevronDown size={16} aria-hidden="true" />
    </span>
  )
}

const speeds = [0.5, 0.75, 1, 1.25]

export function SpeedSelect({ label, rate, setRate, off, disabled }) {
  return (
    <Select
      aria-label={label}
      className="rate"
      value={rate}
      disabled={disabled}
      onChange={event => {
        off?.()
        setRate(Number(event.target.value))
      }}
    >
      {speeds.map(speed => <option key={speed} value={speed}>{speed}x</option>)}
    </Select>
  )
}
