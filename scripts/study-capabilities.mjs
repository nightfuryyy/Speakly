import { accessSync, constants, statSync } from 'node:fs'

export const studyPackPath = 'scratch/Speakly-study.json'

// Never serve the private file from this route; advertise only the capability.
export function sendStudyCapability(req, res, authorized) {
  if (req.url !== '/speakly-capabilities.json') return false
  let personalStudy = false
  if (req.method === 'GET' && authorized && req.headers['x-speakly'] === 'personal' &&
      (!req.headers['sec-fetch-site'] || req.headers['sec-fetch-site'] === 'same-origin')) {
    try {
      accessSync(studyPackPath, constants.R_OK)
      personalStudy = statSync(studyPackPath).isFile()
    } catch {}
  }
  res.writeHead(200, {
    'Content-Type': 'application/json',
    'Cache-Control': 'no-store',
    'Cross-Origin-Resource-Policy': 'same-origin',
    'X-Content-Type-Options': 'nosniff',
  })
  res.end(JSON.stringify({ personalStudy }))
  return true
}
