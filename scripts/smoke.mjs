// Deployed-app smoke test: pages, sign-up, mouse-mode test, cloud save + history. Usage: node scripts/smoke.mjs <baseUrl> [outDir]
import { chromium } from 'playwright'
const base = process.argv[2]
const out = process.argv[3] ?? '../gazetrace-shots'
const browser = await chromium.launch({ executablePath: process.env.CHROME ?? '/usr/bin/google-chrome', args: ['--no-sandbox'] })
const page = await (await browser.newContext({ viewport: { width: 1440, height: 900 } })).newPage()
const errs = []
page.on('pageerror', (e) => errs.push('pageerror: ' + e.message))
page.on('console', (m) => m.type() === 'error' && errs.push('console: ' + m.text()))
page.on('requestfailed', (r) => errs.push('reqfailed: ' + r.url() + ' ' + r.failure()?.errorText))
const tag = new URL(base).hostname.split('.')[0].split('--')[0]
const wait = (ms) => page.waitForTimeout(ms)
const results = []
const ok = (n, v, d = '') => { results.push([n, v]); console.log(v ? 'PASS' : 'FAIL', n, d) }

await page.goto(base + '/'); await wait(1500)
ok('home renders', await page.getByText('exactly how your eyes').count() > 0)
await page.screenshot({ path: `${out}/deployed-${tag}-home.png` })
await page.goto(base + '/demo'); await wait(1200)
ok('demo report renders', await page.getByText('Reading eye-movement report').count() > 0)
await page.screenshot({ path: `${out}/deployed-${tag}-demo.png`, fullPage: true })

// sign up
await page.getByRole('button', { name: 'Sign in' }).click()
await page.getByRole('button', { name: /Create an account/ }).click()
const email = `smoke+${Date.now()}@example.com`
await page.getByPlaceholder('Name (optional)').fill('Smoke Test')
await page.getByPlaceholder('Email').fill(email)
await page.getByPlaceholder(/Password/).fill('Sm0ke-test-pass-123')
await page.locator('.modal button.primary').click()
await wait(3000)
const signedIn = await page.getByRole('button', { name: 'Sign out' }).count() > 0
ok('sign-up -> signed in', signedIn, email)
await page.screenshot({ path: `${out}/deployed-${tag}-signedin.png` })

// mouse-mode test
await page.goto(base + '/test?mode=mouse'); await wait(1000)
await page.getByRole('button', { name: 'Start calibration' }).click(); await wait(400)
for (let k = 0; k < 13; k++) {
  const t = page.locator('.calib-target'); const b = await t.boundingBox()
  await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2); await t.click(); await wait(1350)
}
for (let k = 0; k < 5; k++) {
  const t = page.locator('.calib-target')
  if (await t.count()) { const b = await t.boundingBox(); await page.mouse.move(b.x + b.width / 2 + 5, b.y + b.height / 2 - 3, { steps: 8 }) }
  await wait(1650)
}
await wait(800)
ok('validation shown', await page.getByText('Calibration check').count() > 0)
await page.getByRole('button', { name: 'Continue to reading' }).click(); await wait(400)
await page.getByRole('button', { name: 'Start reading' }).click(); await wait(400)
const db = await page.locator('.reading-stage .calib-target').boundingBox()
await page.mouse.move(db.x + 12, db.y + 12); await wait(2000)
const boxes = await page.locator('.reading-stage [data-w]').evaluateAll((els) => els.map((e) => { const r = e.getBoundingClientRect(); return { x: r.left + r.width * 0.4, y: r.top + r.height / 2 } }))
for (const b of boxes) { await page.mouse.move(b.x, b.y, { steps: 3 }); await wait(190) }
await page.keyboard.press('Space'); await wait(500)
await page.getByRole('button', { name: 'See my report' }).click(); await wait(3500)
ok('results page', await page.getByText('Reading eye-movement report').count() > 0)
ok('saved to account', await page.getByText('Saved to your account').count() > 0)
await page.screenshot({ path: `${out}/deployed-${tag}-results.png`, fullPage: true })
await page.goto(base + '/history'); await wait(2000)
const rows = await page.locator('.card').first().locator('tbody tr').count()
ok('cloud history lists session', rows >= 1, `rows=${rows}`)
await page.screenshot({ path: `${out}/deployed-${tag}-history.png` })
// open cloud session
if (rows) { await page.locator('.card').first().locator('tbody a').first().click(); await wait(2000); ok('cloud session reopens', await page.getByText('Reading eye-movement report').count() > 0) }
// sign out + back in
await page.getByRole('button', { name: 'Sign out' }).click(); await wait(1000)
ok('sign out', await page.getByRole('button', { name: 'Sign in' }).count() > 0)
await page.getByRole('button', { name: 'Sign in' }).click()
await page.getByPlaceholder('Email').fill(email); await page.getByPlaceholder(/Password/).fill('Sm0ke-test-pass-123')
await page.locator('.modal button.primary').click(); await wait(2500)
ok('sign back in', await page.getByRole('button', { name: 'Sign out' }).count() > 0)
console.log('errors:', JSON.stringify([...new Set(errs)].filter((e) => !e.includes('XNNPACK')), null, 1))
await browser.close()
process.exit(results.every((r) => r[1]) ? 0 : 1)
