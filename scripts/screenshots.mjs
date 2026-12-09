// Captures the main views with headless Chrome. Usage: node scripts/screenshots.mjs [baseUrl] [outDir]
import { chromium } from 'playwright'
const base = process.argv[2] ?? 'http://localhost:5191'
const out = process.argv[3] ?? '../gazetrace-shots'
const browser = await chromium.launch({
  executablePath: process.env.CHROME ?? '/usr/bin/google-chrome',
  args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', '--no-sandbox'],
})
const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1, permissions: ['camera'] })
const page = await ctx.newPage()
page.on('pageerror', (e) => console.log('pageerror', e.message))
page.on('console', (m) => m.type() === 'error' && console.log('console', m.text()))
const shot = (n, full = false) => page.screenshot({ path: `${out}/${n}.png`, fullPage: full })
const wait = (ms) => page.waitForTimeout(ms)

await page.goto(base + '/')
await wait(2500)
await shot('01-home')

await page.goto(base + '/demo')
await wait(800)
await shot('02-demo-report-full', true)
// mid-replay frame
await page.getByRole('button', { name: 'Play' }).click()
await wait(9000)
await page.getByRole('button', { name: 'Pause' }).click()
const sp = page.locator('.svgwrap').first()
await sp.screenshot({ path: `${out}/03-scanpath-replay-midway.png` })
await page.locator('input[aria-label="Replay position"]').evaluate((el) => {
  const set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set
  set.call(el, el.max)
  el.dispatchEvent(new Event('input', { bubbles: true }))
})
await wait(300)
await sp.screenshot({ path: `${out}/04-scanpath-complete.png` })
await page.locator('.svgwrap').nth(1).screenshot({ path: `${out}/05-eye-movement-recording.png` })

// webcam setup with a fake camera (no real face, so "No face" is expected)
await page.goto(base + '/test')
await page.getByRole('button', { name: 'Use my webcam' }).click()
await wait(8000)
await shot('06-camera-check')

// full flow in mouse-simulation mode
await page.goto(base + '/test?mode=mouse')
await wait(800)
await page.getByRole('button', { name: 'Start calibration' }).click()
await wait(400)
for (let k = 0; k < 13; k++) {
  const t = page.locator('.calib-target')
  const b = await t.boundingBox()
  await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2)
  if (k === 1) await shot('07-calibration')
  if (k === 8) await shot('07b-calibration-progress')
  await t.click()
  await wait(1350)
}
// validation: follow each target with the pointer
for (let k = 0; k < 5; k++) {
  const t = page.locator('.calib-target')
  if (await t.count()) {
    const b = await t.boundingBox()
    await page.mouse.move(b.x + b.width / 2 + 6, b.y + b.height / 2 - 4, { steps: 8 })
  }
  await wait(1650)
}
await wait(800)
await shot('08-validation-result')
await page.getByRole('button', { name: 'Continue to reading' }).click()
await wait(500)
await shot('09-choose-passage')
await page.getByRole('button', { name: 'Start reading' }).click()
await wait(400)
// drift check
const dot = page.locator('.reading-stage .calib-target')
const db = await dot.boundingBox()
await page.mouse.move(db.x + 12, db.y + 12)
await wait(2000)
// "read" with the pointer: visit words left-to-right, with one look-back near the end
const boxes = await page.locator('.reading-stage [data-w]').evaluateAll((els) => els.map((e) => { const r = e.getBoundingClientRect(); return { x: r.left + r.width * 0.4, y: r.top + r.height / 2 } }))
await page.keyboard.press('KeyG')
let k = 0
for (const b of boxes) {
  await page.mouse.move(b.x, b.y, { steps: 3 })
  await wait(170 + (k % 5) * 25)
  if (k === Math.floor(boxes.length * 0.5)) await shot('10-reading')
  if (k === boxes.length - 12) {
    for (const j of [20, 21, 22]) { await page.mouse.move(boxes[j].x, boxes[j].y, { steps: 3 }); await wait(220) }
  }
  k++
}
await page.keyboard.press('Space')
await wait(500)
await page.locator('input[type=radio]').nth(1).check()
await page.locator('input[type=radio]').nth(4).check()
await shot('11-comprehension')
await page.getByRole('button', { name: 'See my report' }).click()
await wait(1200)
await shot('12-results-mouse-session-full', true)
await page.goto(base + '/history')
await wait(600)
await shot('13-history')
await browser.close()
console.log('done')
