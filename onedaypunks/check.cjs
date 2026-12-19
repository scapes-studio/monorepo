// Run from outside the hosting network with Chrome and playwright-core.
const assert = require('node:assert/strict')
const { createHash } = require('node:crypto')
const { lookup } = require('node:dns/promises')
const { readFileSync } = require('node:fs')
const { join } = require('node:path')
const { chromium } = require('playwright-core')

const manifest = readFileSync(join(__dirname, 'manifest.sha256'), 'utf8').trim().split('\n')
const origin = process.env.EMBED_ORIGIN || 'https://punkscape.xyz'
const minimumDays = Number(process.env.MIN_CERT_DAYS || 14)

async function check(browser, id, width, height, mirror = false) {
  const page = await browser.newPage({ viewport: { width, height }, javaScriptEnabled: false })
  const path = `/onedaypunks/${id}/embed`
  const url = mirror
    ? new URL(`https://scapes-studio.github.io/monorepo${path}.html`)
    : new URL(path, origin)
  const requests = []
  page.on('request', request => requests.push(request.url()))
  page.on('requestfailed', request => console.error(request.url(), request.failure()?.errorText))
  const responsePromise = page.waitForResponse(url.href, { timeout: 15_000 })
  const [, response] = await Promise.all([
    page.setContent(`<body style="margin:0"><iframe sandbox style="display:block;width:100%;height:100%;border:0" src="${url}"></iframe>`, { timeout: 15_000 }),
    responsePromise,
  ])
  assert.equal(response.status(), 200, `${url} returned ${response.status()}`)
  assert.match(response.headers()['content-type'], /^text\/html/)
  const tls = await response.securityDetails()
  const days = Math.floor((tls.validTo - Date.now() / 1000) / 86400)
  assert(days >= minimumDays, `${url.host} TLS certificate expires in ${days} days`)
  const hash = createHash('sha256').update(await response.body()).digest('hex')
  assert.equal(manifest[id], `${hash}  onedaypunks/${id}/embed.html`, `Wrong content for ${url}`)
  assert.deepEqual(requests, [url.href], 'Unexpected external dependency')
  const frame = page.frames().find(frame => frame.url() === url.href)
  assert(frame, `Could not embed ${url}`)
  const image = frame.locator('img')
  await image.waitFor({ state: 'visible', timeout: 5000 })
  const dimensions = await image.evaluate(async img => {
    await img.decode()
    return [img.naturalWidth, img.naturalHeight]
  })
  assert.deepEqual(dimensions, [512, 512])
  const size = Math.min(512, width, height)
  assert.deepEqual(await image.boundingBox(), {
    x: (width - size) / 2, y: (height - size) / 2, width: size, height: size,
  })
  if (process.env.SCREENSHOTS) {
    await page.screenshot({ path: join(process.env.SCREENSHOTS, `${id}-${width}.png`) })
  }
  console.log(`${url} OK, ${width}×${height} sandboxed frame, TLS valid for ${days} days`)
  await page.close()
}

async function main() {
  await lookup(new URL(origin).hostname)
  const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome' })
  try {
    await check(browser, 3678, 390, 720)
    await check(browser, 0, 480, 480)
    await check(browser, 9999, 920, 600)
    const rotating = Math.floor(Date.now() / 300_000) % 10000
    await check(browser, rotating, 360, 360)
    await check(browser, rotating, 512, 512, true)
  } finally {
    await browser.close()
  }
}

main().catch(error => {
  console.error(error)
  process.exitCode = 1
})
