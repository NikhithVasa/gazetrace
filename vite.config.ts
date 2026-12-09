import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// Amplify Gen 3 sets AMPLIFY_BACKEND_URL / AMPLIFY_BACKEND_PUBLISHABLE_KEY for every build of an
// app with a backend (and `aws amplifygen3 local run` sets them for the dev server). The
// publishable key only grants the `anon` role; row level security protects the data.
// The iOS app only knows the site URL; it fetches /backend-config.json to find the backend.
// Both values are already public in the JS bundle (the publishable key only grants `anon`).
const backendConfigFile = {
  name: 'backend-config-json',
  apply: 'build' as const,
  generateBundle(this: any) {
    const url = process.env.AMPLIFY_BACKEND_URL ?? ''
    const publishableKey = process.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY ?? ''
    if (!url || !publishableKey) return
    this.emitFile({ type: 'asset', fileName: 'backend-config.json', source: JSON.stringify({ url, publishableKey, schema: 1 }) })
  },
}

export default defineConfig({
  plugins: [react(), backendConfigFile],
  define: {
    'import.meta.env.AMPLIFY_BACKEND_URL': JSON.stringify(process.env.AMPLIFY_BACKEND_URL ?? ''),
    'import.meta.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY': JSON.stringify(process.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY ?? ''),
  },
  build: { target: 'es2022', chunkSizeWarningLimit: 1200 },
  test: { include: ['src/**/*.test.ts'] },
} as any)
