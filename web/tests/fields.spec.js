import { test, expect } from '@playwright/test'
import { createServer } from 'node:http'
import { spawn } from 'node:child_process'
import { mkdtempSync, existsSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { parse } from 'smol-toml'

test.use({ channel: 'chrome', viewport: { width: 1280, height: 880 } })
const listen = async server => {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  return server.address().port
}
test('private field catalog, shared JSON cards, threshold history and local samples', async ({ page, request }) => {
  const dir = mkdtempSync(join(tmpdir(), 'pulsar-fields-'))
  const file = join(dir, 'board.toml')
  const reserve = createServer()
  const port = await listen(reserve)
  await new Promise(resolve => reserve.close(resolve))
  const received = []
  const api = createServer((req, res) => {
    received.push(req.headers)
    res.writeHead(200, { 'Content-Type': 'application/json' })
    res.end(JSON.stringify({ data: [{ temperature: 7.152, fog: false }], token: 'secret-token',
      nested: { api_key: 'secret-key', label: 'not-returned' }, empty: null }))
  })
  const feed = 'http://127.0.0.1:' + await listen(api) + '/status'
  writeFileSync(file, readFileSync('../config/default.toml', 'utf8') +
    '\n[[source]]\nname="weather"\nurl="' + feed + '"\ninterval=3600\n')
  const app = spawn(process.env.PULSAR_BIN || '../build/Pulsar.app/Contents/MacOS/Pulsar',
    ['--config', file, '--web', String(port)],
    { env: { ...process.env, QT_QPA_PLATFORM: 'offscreen', QT_QUICK_BACKEND: 'software' } })
  const errors = []
  page.on('pageerror', e => errors.push(e.message))
  try {
    await expect.poll(() => existsSync(file + '.studio')).toBe(true)
    const url = new URL(readFileSync(file + '.studio', 'utf8'))
    const headers = { Authorization: 'Bearer ' + url.hash.slice(1) }
    const endpoint = url.origin + '/api'
    headers['X-Revision'] = (await (await request.get(endpoint, { headers })).json()).revision
    expect((await request.get(endpoint + '?fields=weather')).status()).toBe(403)
    expect((await request.post(endpoint + '?fields=weather', { headers, data: feed })).status()).toBe(400)
    expect((await request.post(endpoint + '?fields=device', { headers })).status()).toBe(404)
    expect((await request.post(endpoint + '?fields=' + encodeURIComponent(feed), { headers })).status()).toBe(404)
    expect(received).toHaveLength(0)
    await page.goto(url.href)
    const click = name => page.getByRole('button', { name, exact: true }).click()
    await click('数据源')
    await click('从字段创建卡片')
    await click('读取设备字段')
    const dialog = page.getByRole('dialog')
    await dialog.getByLabel(/data.0.temperature/).check()
    await dialog.getByLabel(/data.0.fog/).check()
    const payload = await (await request.get(endpoint + '?fields=weather', { headers })).text()
    expect(payload).not.toMatch(/token|api_key|secret-key|not-returned|7\.152/)
    expect(received).toHaveLength(1)
    expect(received[0].authorization).toBeUndefined()
    await click('添加 2 张卡片')
    await page.getByLabel('告警上限').fill('7.14')
    await page.getByLabel('告警上限').blur()
    await click('保存到设备')
    await expect(page.getByText('超限样本 1 / 1', { exact: false })).toBeVisible({ timeout: 8000 })
    expect(received).toHaveLength(2)
    const cards = parse(readFileSync(file, 'utf8')).block.filter(b => b.source === 'weather')
    expect(cards.map(b => b.path)).toEqual(['data.0.temperature', 'data.0.fog'])
    const download = page.waitForEvent('download')
    await click('导出分段统计 CSV')
    const csv = readFileSync(await (await download).path(), 'utf8')
    expect(csv).toContain(',1,7.152,7.152,7.152')
    await click('选择 JSON 字段')
    await dialog.getByLabel(/nested.label/).check()
    await click('应用字段')
    await expect(page.getByLabel('字段路径')).toHaveValue('nested.label')
    await expect(page.getByText('超限样本 1 / 1', { exact: false })).toHaveCount(0)
    await click('数据源')
    await click('添加数据源')
    await dialog.getByLabel('地址').fill('https://example.invalid/data')
    await dialog.getByLabel('JSON 样例').fill('{"items":[{"city":"Shanghai","temperature":19}]}')
    await click('解析字段')
    await dialog.getByLabel(/items.0.city/).check()
    await click('添加 1 张卡片')
    await expect(page.getByLabel('字段路径')).toHaveValue('items.0.city')
    expect(received).toHaveLength(2)
    expect(errors).toEqual([])
  } finally {
    app.kill()
    api.close()
    rmSync(dir, { recursive: true, force: true })
  }
})
