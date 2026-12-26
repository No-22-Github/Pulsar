import { test, expect } from '@playwright/test'
import { createServer } from 'node:http'
import { spawn } from 'node:child_process'
import { mkdtempSync, existsSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { parse } from 'smol-toml'

test.use({ channel: 'chrome', viewport: { width: 1500, height: 960 } })
async function listen(server) {
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve))
  return server.address().port
}
test('command cards only act on saved verbs and confirm via independent status GET', async ({
  page,
  request,
}) => {
  const dir = mkdtempSync(join(tmpdir(), 'control-')),
    file = join(dir, 'board.toml')
  const reserve = createServer()
  const port = await listen(reserve)
  await new Promise((resolve) => reserve.close(resolve))
  let enabled = false,
    redirect = false
  const writes = []
  const api = createServer(async (req, res) => {
    if (req.url === '/state') return res.end(JSON.stringify({ data: { enabled } }))
    let body = ''
    for await (const part of req) body += part
    writes.push([req.method, req.url, body])
    if (redirect) {
      res.writeHead(307, { Location: '/other' })
      return res.end()
    }
    await new Promise((resolve) => setTimeout(resolve, 350))
    enabled = req.url === '/enable'
    res.writeHead(204)
    res.end()
  })
  const base = 'http://127.0.0.1:' + (await listen(api))
  const app = spawn(
    process.env.PULSAR_BIN || '../build/Pulsar.app/Contents/MacOS/Pulsar',
    ['--config', file, '--web', String(port)],
    { env: { ...process.env, QT_QPA_PLATFORM: 'offscreen', QT_QUICK_BACKEND: 'software' } },
  )
  try {
    await expect.poll(() => existsSync(file + '.studio')).toBe(true)
    const url = new URL(readFileSync(file + '.studio', 'utf8'))
    page.setDefaultTimeout(6500)
    await page.goto(url.href)
    const click = (name) => page.getByRole('button', { name, exact: true }).click()
    await click('组件库')
    await click('添加 HTTP 开关')
    await page.getByLabel('状态接口 GET').fill(base + '/state')
    await page.getByLabel('状态字段', { exact: true }).fill('data.enabled')
    await page.getByLabel('开启地址').fill(base + '/enable')
    await page.getByLabel('开启请求体').fill('{"enabled":true}')
    await page.getByLabel('关闭地址').fill(base + '/disable')
    await page.getByLabel('关闭方法').selectOption('PUT')
    await click('保存到设备')
    await expect(page.getByText('已同步')).toBeVisible()
    const id = parse(readFileSync(file, 'utf8')).block.at(-1).id
    const headers = { Authorization: 'Bearer ' + url.hash.slice(1) }
    const endpoint = url.origin + '/api'
    const read = async () => (await request.get(endpoint, { headers })).json()
    headers['X-Revision'] = (await read()).revision
    const act = (data) => request.post(endpoint + '?control=' + id, { headers, data })
    await expect.poll(async () => (await read()).values[id]?.on).toBe(false)
    expect(writes).toHaveLength(0)
    expect((await act('restart')).status()).toBe(400)
    await click('开启')
    expect((await act('on')).status()).toBe(400)
    await expect.poll(async () => (await read()).values[id]?.on).toBe(true)
    expect((await act('off')).ok()).toBe(true)
    await expect.poll(async () => (await read()).values[id]?.on).toBe(false)
    expect(writes).toEqual([
      ['POST', '/enable', '{"enabled":true}'],
      ['PUT', '/disable', ''],
    ])
    redirect = true
    await act('on')
    await expect.poll(async () => (await read()).values[id]?.actionError).toBe('HTTP 307')
    expect(writes).toHaveLength(3)
    await click('组件库')
    await click('添加服务控制')
    await page.getByLabel('服务地址').fill('systemd://example.service')
    await click('保存到设备')
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).block.at(-1)).toMatchObject({ type: 'service', path: 'state' })
  } finally {
    app.kill()
    api.closeAllConnections()
    api.close()
    rmSync(dir, { recursive: true, force: true })
  }
})
