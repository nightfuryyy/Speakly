// Personal mode only. Never install this route on the shared preview.
import { preview } from 'vite'
import { contentResponse } from './worker/content.js'
import { readFileSync } from 'node:fs'
import { sendStudyCapability, studyPackPath } from './scripts/study-capabilities.mjs'
import { formatEnv, readKeys } from './src/env.js'
const host = '127.0.0.1',
  port = 4174
await preview({
  configFile: false,
  envFile: false,
  preview: { host, port, strictPort: true, cors: false },
  plugins: [
    {
      name: 'personal-keys',
      configurePreviewServer(server) {
        const local = (req) =>
          req.socket.remoteAddress === host &&
          req.headers.host === host + ':' + port &&
          !req.headers.forwarded &&
          !req.headers['x-forwarded-for']
        server.middlewares.use((req, res, next) => {
          if (!sendStudyCapability(req, res, local(req))) next()
        })
        server.middlewares.use('/__speakly/content', async (req, res) => {
          if (req.method !== 'GET' || !local(req) || req.headers['sec-fetch-site'] === 'cross-site') {
            res.writeHead(403)
            res.end()
            return
          }
          const url = 'http://' + host + ':' + port + req.originalUrl
          const response = await contentResponse(new Request(url), process.env)
          res.writeHead(response.status, Object.fromEntries(response.headers))
          res.end(await response.text())
        })
        server.middlewares.use('/__speakly', (req, res) => {
          const study = req.url === '/study'
          res.setHeader('Cache-Control', 'no-store')
          res.setHeader('Content-Type', 'text/plain')
          res.setHeader('Cross-Origin-Resource-Policy', 'same-origin')
          if (
            (!study && req.url !== '/keys') ||
            req.method !== 'POST' ||
            !local(req) ||
            req.headers.origin !== 'http://' + host + ':' + port ||
            req.headers['x-speakly'] !== (study ? 'personal' : 'local')
          ) {
            res.writeHead(403)
            res.end()
            return
          }
          try {
            res.end(
              study
                ? readFileSync(studyPackPath)
                : formatEnv(readKeys(readFileSync('.env', 'utf8'))),
            )
          } catch {
            res.writeHead(404)
            res.end()
          }
        })
      },
    },
  ],
})
console.log('Speakly · http://127.0.0.1:' + port)
