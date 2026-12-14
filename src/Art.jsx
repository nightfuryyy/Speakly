import React from 'react'
import { Bus, Hotel, CalendarClock, Stethoscope, GraduationCap, Wrench, PackageSearch, Map } from 'lucide-react'

const extraIcons = [Bus, Hotel, CalendarClock, Stethoscope, GraduationCap, Wrench, PackageSearch, Map]
const colors = ['#f1e8db', '#e8ede9', '#f2e5de', '#eee7dd', '#f3eadb', '#e7ece8']
export const backgrounds = ['#efede6', '#ebe9e1', '#f1eae3', '#efeae1', '#f2ece0', '#e9ede8']
const illustrations = [
  <g transform="rotate(9 32 32)">
    <ellipse cx="33" cy="54" rx="21" ry="4" fill="#a75031" opacity=".17" />
    <path fill="#fff4d5" d="M14 19h36l-4 33q-13 6-28 0Z" />
    <path fill="#f4b780" d="M41 21h9l-4 31-8 2Z" />
    <path fill="#bd6335" d="M14 27h36l-2 18q-16 4-32 0z" />
    <path fill="#dfa05c" d="M14 27h28l-2 19q-13 2-24-1z" />
    <path fill="#6d3629" d="M11 21q-1-6 3-7l2-5q14-4 31 0l2 5q4 0 4 7Z" />
    <path fill="#98502a" d="M16 10q11-3 28-1l1 4H15zM11 17h37v2H11z" />
    <ellipse cx="32" cy="37" rx="6" ry="8" fill="#7d3a20" transform="rotate(34 32 37)" />
    <path d="M36 31q-6 3-5 7t-4 4" stroke="#f5bf7b" strokeWidth="1.5" />
  </g>,
  <g>
    <path d="M2 42q3-6 9-6 6-8 14 4h-5q-4 4-18 2m40 9q2-6 7-5 6-10 10 0l5 5" fill="#fff" />
    <g transform="rotate(-39 32 32)">
      <path d="M23 29 15 6q6-3 10 2l18 21-8 7-10-1z" fill="#3186e7" />
      <path d="M3 34q7-6 38-6 15-1 20 6-3 8-46 4z" fill="#fff" />
      <path d="M3 34q37 6 58 0-5 8-45 5Z" fill="#99c5f2" />
      <path d="M3 34 1 21q4-2 7 2l9 10z" fill="#357de1" />
      <path d="M25 34 13 56h8l22-22" fill="#579ffa" />
      <path d="M15 52h10l-5 5h-7z" fill="#2869d4" />
      <path d="M52 29q4 0 7 3h-8zM29 31h3m4 0h3m4 0h3" stroke="#27457e" strokeWidth="2" />
    </g>
  </g>,
  <g transform="rotate(-9 32 32)">
    <rect x="21" y="10" width="22" height="16" rx="6" stroke="#633920" strokeWidth="5" />
    <rect x="5" y="19" width="54" height="35" rx="6" fill="#874026" />
    <rect x="5" y="18" width="49" height="34" rx="5" fill="#c46a38" />
    <path fill="#f1944f" d="M5 24q0-6 6-6h42q6 0 6 6v8q-27 10-54 0Z" />
    <path fill="#9c4e2c" d="M13 18h5v34h-5zm31 0h5v34h-5z" />
    <rect x="26" y="32" width="11" height="10" rx="2" fill="#ffcb5c" />
    <path d="M29 36h5" stroke="#995222" strokeWidth="2" />
  </g>,
  <g transform="rotate(8 32 32)">
    <path d="M15 20h36l9 34-38 3z" fill="#cc356d" />
    <path d="M11 20h36l-3 37H5z" fill="#ff77a1" />
    <path d="M11 20h24L7 48z" fill="#ff99b9" />
    <path d="M18 27Q17 5 28 6t9 21" stroke="#9e285a" strokeWidth="3.8" strokeLinecap="round" />
    <path d="M25 48q-16-10-7-13 4-1 7 3 4-6 9-2 4 4-9 12" fill="#ffdfef" />
  </g>,
  <g>
    <path d="M9 53 26 7q22 3 32 21L13 58q-6 4-4-5" fill="#dd721e" />
    <path d="M9 52 25 10q22 3 28 18L12 55q-5 2-3-3" fill="#ffce50" />
    <path d="M24 9q17 1 30 19" stroke="#ff9242" strokeWidth="9" strokeLinecap="round" />
    <path d="M26 7q14 2 27 17" stroke="#ffb570" strokeWidth="4" strokeLinecap="round" />
    <circle cx="28" cy="23" r="6" fill="#e14725" />
    <circle cx="40" cy="31" r="4.5" fill="#e14725" />
    <circle cx="20" cy="42" r="5" fill="#e14725" />
    <path fill="#6c962c" d="M24 36q3-9 9-5-2 6-9 5m11-13q3-6 7 1-4 4-7-1" />
  </g>,
  <g>
    <path fill="#2c9b8b" d="M60 39q0-13-18-13T23 39q0 13 20 13l12 5-2-7q7-5 7-11" />
    <path fill="#68c5a5" d="M51 27Q51 9 27 9T3 27q0 9 9 14l-3 9 15-6q27 0 27-17" />
    <path stroke="white" strokeWidth="5" strokeDasharray="0 9" strokeLinecap="round" d="M18 27h20" />
  </g>,
]
export function Art({ id }) {
  const Icon = extraIcons[id - illustrations.length]
  return (
    <span className="art" style={{ backgroundColor: colors[id % colors.length] }}>
      {Icon ? <Icon color="#893423" strokeWidth={1.65} aria-hidden="true" /> : (
        <svg viewBox="0 0 64 64" fill="none" aria-hidden="true">{illustrations[id]}</svg>
      )}
    </span>
  )
}
export function HeroArt({ id }) {
  return id === 0 ? (
    <img className="cafe" src="/cafe.svg" alt="" />
  ) : (
    <div className="heroArt">
      <Art id={id} />
      <span>✦</span>
      <span>✦</span>
    </div>
  )
}
