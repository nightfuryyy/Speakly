import { defineConfig } from 'vite'
export default defineConfig({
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
})
