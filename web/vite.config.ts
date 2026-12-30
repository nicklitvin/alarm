import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// Two pages: the home page, and a shared note's page (vercel.json sends /n/<id> there).
export default defineConfig({
  plugins: [react()],
  build: { rollupOptions: { input: ['index.html', 'note.html'] } },
})
