import { createClient } from '@aws-amplifygen3/backend-client-js'

/**
 * Amplify Gen 3 backend client. The URL and publishable key are injected by Amplify at build
 * time (vite.config.ts `define`). Without them (plain `npm run dev`), the app runs in
 * guest mode and keeps sessions in localStorage only.
 */
let client: ReturnType<typeof createClient<any>> | undefined

export const backendConfigured = Boolean(import.meta.env.AMPLIFY_BACKEND_URL && import.meta.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY)

export function backend() {
  if (!backendConfigured) return null
  if (!client) client = createClient(import.meta.env.AMPLIFY_BACKEND_URL, import.meta.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY)
  return client
}
