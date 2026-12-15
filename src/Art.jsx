import React from 'react'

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
  // Bus
  <g transform="rotate(-6 32 32)">
    <path d="M15 45v10m34-10v10" stroke="#473835" strokeWidth="9" strokeLinecap="round" />
    <rect x="9" y="7" width="46" height="45" rx="9" fill="#d67b25" />
    <rect x="9" y="7" width="41" height="42" rx="8" fill="#ffbf4a" />
    <rect x="13" y="16" width="38" height="21" rx="4" fill="#446676" />
    <path fill="#b3e5e2" d="M15 18h16v15H15zm18 0h16v15H33z" />
    <path fill="#def8ef" d="M15 18h14L15 32zm18 0h11L33 29z" />
    <path d="M24 12h16m-15 34h14" stroke="#865026" strokeWidth="3" strokeLinecap="round" />
    <circle cx="17" cy="43" r="3" fill="#fff9d8" /><circle cx="47" cy="43" r="3" fill="#fff9d8" />
  </g>,
  // Hotel bell
  <g>
    <rect x="25" y="9" width="14" height="5" rx="2" fill="#926039" />
    <path d="M32 14v9" stroke="#b47f35" strokeWidth="5" />
    <path fill="#ce8432" d="M8 46Q9 19 32 19t24 27z" />
    <path fill="#ffc956" d="M8 43Q9 19 31 19q16 0 18 24z" />
    <path d="M17 37q2-9 10-11" stroke="#fff3ae" strokeWidth="5" strokeLinecap="round" />
    <rect x="4" y="44" width="56" height="10" rx="5" fill="#874327" />
    <rect x="5" y="44" width="54" height="5" rx="2.5" fill="#bc6a36" />
    <path d="M12 13l4 5m36-5-4 5" stroke="#e49835" strokeWidth="3" strokeLinecap="round" />
  </g>,
  // Reschedule
  <g transform="rotate(6 32 32)">
    <rect x="6" y="11" width="48" height="43" rx="6" fill="#d68b66" />
    <rect x="6" y="10" width="46" height="40" rx="5" fill="#fff8e6" />
    <path d="M6 22v-7q0-5 5-5h37q5 0 5 5v7Z" fill="#e26955" />
    <path d="M17 7v8m24-8v8" stroke="#813e31" strokeWidth="4" strokeLinecap="round" />
    <path d="M14 29h19M14 39h10" stroke="#e8af76" strokeWidth="4" strokeDasharray="5 5" />
    <circle cx="45" cy="43" r="15" fill="#438e86" /><circle cx="45" cy="43" r="11" fill="#defff2" />
    <path d="M45 35v8l5 3" stroke="#285d61" strokeWidth="3" strokeLinecap="round" />
  </g>,
  // Clinic bag
  <g transform="rotate(-7 32 32)">
    <rect x="22" y="10" width="20" height="15" rx="4" stroke="#793840" strokeWidth="5" />
    <rect x="5" y="18" width="54" height="35" rx="7" fill="#b13d4d" />
    <rect x="5" y="17" width="48" height="34" rx="7" fill="#ee6a63" />
    <path d="M12 23h15" stroke="#ffae89" strokeWidth="3" strokeLinecap="round" />
    <circle cx="30" cy="35" r="12" fill="#fff6db" />
    <path d="M30 28v14m-7-7h14" stroke="#d54a45" strokeWidth="5" />
  </g>,
  // Open book
  <g transform="rotate(5 32 32)">
    <path d="M4 17q14-6 28 2 14-8 28-2v36q-16-4-28 2-12-6-28-2z" fill="#347597" />
    <path d="M8 12q14-4 24 3v35q-10-7-24-4z" fill="#fff9da" />
    <path d="M56 12q-14-4-24 3v35q10-7 24-4z" fill="#ffe7bb" />
    <path d="M14 21q6-1 12 2m-12 6q6-1 12 2m-12 6q6-1 10 1m14-10q6-3 12-2m-12 10q6-3 12-2"
      stroke="#d69250" strokeWidth="2.5" strokeLinecap="round" />
    <path d="M41 11l8-1v13l-4-3-4 4z" fill="#e26c46" />
  </g>,
  // Home repair
  <g>
    <path d="M11 29 30 10l19 19v26H11z" fill="#f8c878" />
    <path d="M5 32 30 8l25 24" stroke="#bf5739" strokeWidth="7" strokeLinejoin="round" strokeLinecap="round" />
    <path d="M18 32h12v12H18z" fill="#79b7bd" />
    <path d="m31 54 16-16" stroke="#475363" strokeWidth="10" strokeLinecap="round" />
    <path d="M55 27a11 11 0 1 0 5 6l-7 7-6-6z" fill="#73889d" />
    <circle cx="31" cy="54" r="2" fill="#e0ebf0" />
  </g>,
  // Parcel search
  <g>
    <path d="M6 17 29 6l23 11-23 11z" fill="#fdc67d" />
    <path d="M6 17 29 28v29L6 46z" fill="#eb9b55" />
    <path d="M52 17 29 28v29l23-11z" fill="#bf703b" />
    <path d="m15 13 8-4 22 11-8 4z" fill="#ffebc4" />
    <path d="M37 24l8-4v10l-8 4z" fill="#f4c281" />
    <circle cx="43" cy="39" r="11" fill="#aedfe0" stroke="#326471" strokeWidth="4" />
    <path d="m51 48 8 8" stroke="#274652" strokeWidth="6" strokeLinecap="round" />
    <path d="M38 39q0-4 5-5" stroke="#f2ffff" strokeWidth="3" strokeLinecap="round" />
  </g>,
  // Trip planning
  <g>
    <path d="m5 19 18-8 18 8 18-8v37l-18 8-18-8-18 8z" fill="#72bda1" />
    <path d="m23 11 18 8v37l-18-8z" fill="#48a483" />
    <path d="M7 44q10-15 16-9l16 8 18-8" stroke="#ffe9aa" strokeWidth="5" />
    <path d="M33 36s-13-12-13-20a13 13 0 0 1 26 0c0 8-13 20-13 20" fill="#db5938" />
    <circle cx="33" cy="16" r="6" fill="#ffe8c3" />
  </g>,
]
export function Art({ id }) {
  return (
    <span className="art" style={{ backgroundColor: colors[id % colors.length] }}>
      <svg viewBox="0 0 64 64" fill="none" aria-hidden="true">
        {illustrations[id] || illustrations[5]}
      </svg>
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
