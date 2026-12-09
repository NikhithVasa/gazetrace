import { chromium } from 'playwright'
const site = process.argv[2]
const b = await chromium.launch({ executablePath: '/usr/bin/google-chrome', args: ['--no-sandbox'] })
const p = await b.newPage({ viewport: { width: 1280, height: 900 } })
await p.goto(site + '/history')
await p.setInputFiles('[data-testid=import-json]', 'ios/fixtures/ios-session.json')
await p.waitForURL(/\/results\//, { timeout: 15000 })
await p.waitForSelector('[data-testid=ios-extras]', { timeout: 15000 })
console.log('url', p.url())
console.log('extras:', (await p.textContent('[data-testid=ios-extras]')).trim())
console.log('source label present:', (await p.content()).includes('iPhone TrueDepth'))
await p.screenshot({ path: '/workspace/gazetrace-shots/14-web-opens-iphone-session.png', fullPage: false })
await b.close()
