import { readdirSync } from 'node:fs'
import { defineConfig } from 'vite'
export default defineConfig(({ mode }) => ({
  define: {
    __SPEAKLY_WORDS__: JSON.stringify(
      readdirSync('public/audio/words')
        .filter((name) => name.endsWith('.mp3'))
        .map((name) => name.slice(0, -4)),
    ),
  },
  build: mode === 'portable' ? { rolldownOptions: { output: { codeSplitting: false } } } : {},
  server: {
    fs: {
      deny: ['.env', '.env.*', '*.{crt,pem}', '**/.git/**', '**/scratch/**', '**/private-media/**'],
    },
    host: '0.0.0.0',
    port: 3000,
    strictPort: true,
    allowedHosts: ['.preview.chatgpt.site'],
  },
  preview: { strictPort: true, allowedHosts: ['.preview.chatgpt.site'] },
}))
