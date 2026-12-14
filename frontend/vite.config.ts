import path from 'node:path'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

const applicationPlane = process.env.VITE_APPLICATION_PLANE ?? 'combined'
const applicationEntries = {
  combined: '/src/main.tsx',
  public: '/src/main-public.tsx',
  'private-root': '/src/main-private-root.tsx',
} as const

if (!(applicationPlane in applicationEntries)) {
  throw new Error(`Unsupported VITE_APPLICATION_PLANE: ${applicationPlane}`)
}

// https://vite.dev/config/
export default defineConfig({
  plugins: [
    {
      name: 'after-four-application-plane-entry',
      transformIndexHtml: {
        order: 'pre',
        handler(html) {
          return html.replace('/src/main.tsx', applicationEntries[applicationPlane as keyof typeof applicationEntries])
        },
      },
    },
    react(),
    tailwindcss(),
  ],
  server: {
    proxy: {
      '/api': process.env.VITE_BACKEND_ORIGIN ?? 'http://127.0.0.1:3000',
    },
  },
  resolve: {
    alias: {
      '@': path.resolve(import.meta.dirname, './src'),
    },
  },
})
