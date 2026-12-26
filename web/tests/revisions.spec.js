import { test, expect } from '@playwright/test'
import { spawn } from 'node:child_process'
import { mkdtempSync, readFileSync, existsSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createServer } from 'node:net'
import { parse } from 'smol-toml'

test.use({ channel: 'chrome', viewport: { width: 1280, height: 860 } })
test('undo, recover a draft and merge concurrent edits', async ({ page, request }) => {
  const dir = mkdtempSync(join(tmpdir(), 'pulsar-'))
  const file = join(dir, 'board.toml')
  const listener = createServer()
  await new Promise((resolve) => listener.listen(0, '127.0.0.1', resolve))
  const port = listener.address().port
  await new Promise((resolve) => listener.close(resolve))
  const app = spawn(
    process.env.PULSAR_BIN || '../build/Pulsar.app/Contents/MacOS/Pulsar',
    ['--config', file, '--web', String(port)],
    { env: { ...process.env, QT_QPA_PLATFORM: 'offscreen', QT_QUICK_BACKEND: 'software' } },
  )
  const errors = []
  page.on('pageerror', (e) => errors.push(e.message))
  try {
    await expect.poll(() => existsSync(file + '.studio')).toBe(true)
    const url = new URL(readFileSync(file + '.studio', 'utf8'))
    await page.goto(url.href)
    await expect(page.getByText('已连接')).toBeVisible()
    await expect(page.locator('.tile')).toHaveCount(6)
    const button = (name) => page.getByRole('button', { name, exact: true })
    const title = page.getByLabel('标题', { exact: true })
    const first = page.locator('.blockCard').first()
    const key = (combo) => page.keyboard.press(combo)
    const editRemote = async (needle, value) => {
      const headers = { Authorization: 'Bearer ' + url.hash.slice(1) }
      const api = url.origin + '/api'
      const before = await (await request.get(api, { headers })).json()
      const result = await request.post(api, {
        headers: { ...headers, 'X-Revision': before.revision },
        data: before.config.replace(needle, value),
      })
      expect(result.status()).toBe(200)
    }
    const bounds = await first.boundingBox()
    const mid = bounds.x + bounds.width / 2
    const y = bounds.y + bounds.height / 2
    await page.mouse.move(mid, y)
    await page.mouse.down()
    await page.mouse.move(mid + 56, y, { steps: 8 })
    await expect(page.locator('.ghost')).toBeVisible()
    await key('Escape')
    await page.mouse.up()
    await expect(page.locator('.ghost')).toHaveCount(0)
    await expect(button('撤销')).toBeDisabled()
    await page.mouse.move(mid, y)
    await page.mouse.down()
    await page.mouse.move(mid + 55, y, { steps: 9 })
    await page.mouse.up()
    await expect(page.getByLabel('列', { exact: true })).toHaveValue('2')
    await button('撤销').click()
    await expect(button('撤销')).toBeDisabled()
    await expect(page.getByLabel('列', { exact: true })).toHaveValue('1')
    await first.click()
    await key('ArrowRight')
    await expect(page.getByLabel('列', { exact: true })).toHaveValue('2')
    await key('Shift+ArrowDown')
    await key('Control+z')
    await expect(page.getByLabel('列', { exact: true })).toHaveValue('2')
    await key('Control+z')
    await expect(button('撤销')).toBeDisabled()
    await key('Control+Shift+z')
    await expect(page.getByLabel('列', { exact: true })).toHaveValue('2')
    await title.fill('Core')
    await expect(button('重做')).toBeDisabled()
    await page.reload()
    await expect(title).toHaveValue('Core')
    await expect(page.getByText('已恢复此标签页的未保存草稿')).toBeVisible()
    await button('操作历史').click()
    await expect(page.locator('.steps button')).toHaveCount(3)
    await page.screenshot({ path: '../build/studio-history.png' })
    await page.locator('.steps button').first().click()
    await expect(title).toHaveValue('CPU')
    await button('重做').click()
    await button('重做').click()
    await expect(title).toHaveValue('Core')
    await title.focus()
    await key('Control+s')
    await expect(page.getByText('已同步')).toBeVisible()
    await page.reload()
    await button('撤销').click()
    await expect(title).toHaveValue('CPU')
    await button('重做').click()
    await expect(title).toHaveValue('Core')
    await title.fill('Local')
    await editRemote('MEM', 'Memory')
    await button('保存到设备').click()
    await button('合并修改').click()
    await expect(button('合并修改')).toHaveCount(0)
    await expect(title).toHaveValue('Local')
    expect(readFileSync(file, 'utf8')).not.toContain('Local')
    await button('保存到设备').click()
    await expect(page.getByText('已同步')).toBeVisible()
    const config = parse(readFileSync(file, 'utf8'))
    expect(config.block[0].title).toBe('Local')
    expect(config.block[1].title).toBe('Memory')
    await title.fill('In browser')
    await editRemote('Local', 'On device')
    await button('保存到设备').click()
    await button('合并修改').click()
    await expect(page.getByRole('alert')).toContainText('两边都改了')
    await expect(title).toHaveValue('In browser')
    expect(readFileSync(file, 'utf8')).toContain('On device')
    await button('撤销').click()
    await button('合并修改').click()
    await expect(title).toHaveValue('On device')
    await key('/')
    await page.getByLabel('搜索全部卡片').fill('Memory')
    await page.locator('.entry').filter({ hasText: 'Memory' }).click()
    await expect(title).toHaveValue('Memory')
    await key('Escape')
    await button('专注模式').click()
    await expect(page.locator('aside.properties')).not.toBeVisible()
    await key('Escape')
    await expect(page.locator('aside.properties')).toBeVisible()
    await page.setViewportSize({ width: 390, height: 844 })
    await page.screenshot({ path: '../build/studio-mobile.png' })
    expect(await page.evaluate(() => document.body.scrollWidth)).toBe(390)
    await button('页面和卡片').click()
    await expect(page.getByLabel('搜索全部卡片')).toBeVisible()
    await button('收起页面和卡片').click({ position: { x: 368, y: 130 } })
    await expect(page.getByLabel('搜索全部卡片')).not.toBeVisible()
    expect(errors).toEqual([])
  } finally {
    app.kill()
    rmSync(dir, { force: true, recursive: true })
  }
})
