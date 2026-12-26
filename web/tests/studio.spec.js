import { test, expect } from '@playwright/test'
import { spawn } from 'node:child_process'
import { mkdtempSync, readFileSync, existsSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createServer } from 'node:net'
import { parse } from 'smol-toml'

test.use({ channel: 'chrome', viewport: { width: 1280, height: 860 } })
test('edit and reload the embedded studio', async ({ page }) => {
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
    await page.route('**/api*', async route => {
      if(route.request().method()!=='GET') return route.continue()
      const response=await route.fetch()
      if (!response.ok()) return route.fulfill({response})
      const json=await response.json()
      if (json.device) {
        json.device.battery=67
        json.device.powered=true
      }
      await route.fulfill({response,json})
    })
    await page.goto(readFileSync(file + '.studio', 'utf8'))
    await expect(page.getByText('已连接')).toBeVisible()
    await expect(page.locator('.tile')).toHaveCount(6)
    await expect(page.locator('.deviceBar strong')).toHaveText(/^\d\d:\d\d$/)
    await expect(page.locator('.battery')).toHaveText('67')
    await expect(page.locator('.power svg')).toBeVisible()
    const network = page.locator('.net-body')
    await expect(network).toHaveAttribute('data-layout', 'strip')
    await page.screenshot({ path: '../build/studio.png' })
    // Move onto an auto-placed card and back without letting go. Its new
    // rectangle must be visible before pointerup, with only one preview per id.
    const first = page.locator('.blockCard').first()
    const second = page.locator('.blockCard').nth(1)
    const a = await first.boundingBox(),
      b = await second.boundingBox()
    await page.mouse.move(a.x + a.width / 2, a.y + a.height / 2)
    await page.mouse.down()
    await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2, { steps: 5 })
    await expect(second).toHaveClass(/shifted/)
    await expect(second).toHaveCSS('grid-column-start', '1')
    await expect(first).toHaveCSS('grid-column-start', '5')
    await expect(page.locator('.tile')).toHaveCount(6)
    await page.screenshot({ path: '../build/shift.png' })
    await page.mouse.move(a.x + a.width / 2, a.y + a.height / 2, { steps: 5 })
    await page.mouse.up()
    await expect(second).toHaveCSS('grid-column-start', '5')
    await expect(page.locator('.shifted')).toHaveCount(0)
    await expect(page.getByText('已同步')).toBeVisible()
    await page.locator('.entry').filter({ hasText: 'System History' }).click()
    await expect(page.locator('.tile.history')).toBeInViewport({ ratio: 0.7 })
    await network.click()
    const dimension = async (label, value) => {
      const input = page.getByLabel(label, { exact: true })
      await input.fill(String(value))
      await input.blur()
      await expect(input).toHaveValue(String(value))
    }
    await dimension('宽', 3)
    await dimension('高', 3)
    await expect(network).toHaveAttribute('data-layout', 'stack')
    const down = await network.getByText('↓ Download').boundingBox()
    const up = await network.getByText('↑ Upload').boundingBox()
    expect(up.y - down.y).toBeGreaterThan(36)
    await dimension('高', 6)
    await expect(network.locator('svg')).toHaveCount(2)
    await dimension('高', 2)
    await dimension('宽', 8)
    await expect(network).toHaveAttribute('data-layout', 'strip')
    await page.getByText('解除固定', { exact: true }).click()
    const history = page.locator('.tile.history')
    await history.click()
    for (const [w, h] of [
      [6, 4],
      [8, 2],
      [3, 6],
      [2, 2],
      [4, 11],
    ]) {
      await dimension('宽', w)
      await dimension('高', h)
      await expect(history.locator('svg')).toHaveCount(w === 2 ? 0 : 3)
      await history.screenshot({ path: '../build/history-' + w + 'x' + h + '.png' })
      const plots = await history
        .locator('.plot')
        .evaluateAll((nodes) => nodes.map((el) => el.getBoundingClientRect().toJSON()))
      const rect = await history.boundingBox()
      if (w === 8) {
        expect(plots[1].x).toBeGreaterThan(plots[0].x + 80)
        expect(plots[1].y).toBe(plots[0].y)
      } else {
        expect(plots[0].width).toBeGreaterThan(rect.width * 0.8)
        expect(plots[1].y).toBeGreaterThan(plots[0].y)
      }
      expect(plots[2].bottom).toBeLessThanOrEqual(rect.y + rect.height)
    }
    await dimension('宽', 8)
    await page.getByText('解除固定', { exact: true }).click()
    await page.locator('.blockCard').first().click()
    await page.getByLabel('标题').fill('Processor')
    const configButton = page.getByRole('button', { name: '看板配置', exact: true })
    const dialog = page.getByRole('dialog')
    await configButton.click()
    const raw = dialog.getByLabel('TOML')
    await expect(raw).toHaveAttribute('readonly', '')
    await dialog.getByText('返回看板').click()
    await expect(page.getByLabel('标题')).toHaveValue('Processor')
    await configButton.click()
    await dialog.getByText('编辑 TOML').click()
    await raw.fill('invalid')
    await dialog.getByText('应用到草稿').click()
    await expect(dialog.getByRole('alert')).toBeVisible()
    await page.keyboard.press('Escape')
    await expect(dialog).toHaveCount(0)
    await expect(page.getByLabel('标题')).toHaveValue('Processor')
    await configButton.click()
    await dialog.getByText('编辑 TOML').click()
    const draft = await raw.inputValue()
    await raw.fill(draft.replace('Processor', 'Draft CPU'))
    await dialog.getByText('应用到草稿').click()
    await expect(page.getByLabel('标题')).toHaveValue('Draft CPU')
    expect(readFileSync(file, 'utf8')).not.toContain('Draft CPU')
    await page.getByLabel('标题').fill('Processor')
    await page.getByText('添加卡片', { exact: true }).click()
    await page.getByRole('button', { name: '数据源', exact: true }).click()
    await page.getByText('添加数据源', { exact: true }).click()
    await expect(dialog.getByText('确认添加')).toBeDisabled()
    await dialog.getByLabel('地址').fill('bad-address')
    await expect(dialog.getByText('确认添加')).toBeDisabled()
    await dialog.getByText('取消').click()
    await expect(page.getByLabel('地址')).toHaveCount(1)
    await page.getByRole('button', { name: '卡片', exact: true }).click()
    await page.getByTitle('移除卡片').click()
    await page.getByTitle('下移').click()
    await page.getByRole('button', { name: '保存到设备' }).click()
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).block[1].title).toBe('Processor')
    await page.reload()
    await expect(page.locator('.tile').nth(1)).toContainText('Processor')
    await page.getByTitle('新建页面并添加卡片').click()
    await page.getByLabel('标题').fill('API')
    await page.getByRole('button', { name: '数据源', exact: true }).click()
    await page.getByText('添加数据源').click()
    await expect(page.getByLabel('地址')).toHaveCount(2)
    await dialog.getByLabel('地址').fill('systemd://docker.service')
    await dialog.getByText('确认添加').click()
    await page.getByRole('button', { name: '卡片', exact: true }).click()
    await page.getByLabel('数据源').selectOption({ index: 1 })
    await page.getByRole('button', { name: '保存到设备' }).click()
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).block.at(-1).path).toBe('state')
    await page.getByText('第 1 页', { exact: true }).first().click()
    const drag = async (target, x, y) => {
      const rect = await target.boundingBox()
      const pitch = (await page.locator('.stage').boundingBox()).width / 8
      const sx = rect.x + rect.width / 2,
        sy = rect.y + rect.height / 2
      await page.mouse.move(sx, sy)
      await page.mouse.down()
      await page.mouse.move(sx + x * pitch, sy + y * pitch, { steps: 6 })
      await expect(page.locator('.ghost')).toBeVisible()
      await page.mouse.up()
    }
    await drag(page.locator('.handle'), -1, -1)
    await expect(page.getByLabel('宽', { exact: true })).toHaveValue('3')
    await drag(page.locator('.blockCard').first(), 2, 1)
    await expect(page.getByLabel('列', { exact: true })).toHaveValue('3')
    await page.getByRole('button', { name: '保存到设备' }).click()
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).block[0]).toMatchObject({
      col: 3,
      row: 2,
      span_col: 3,
      span_row: 3,
    })
    await page.reload()
    await expect(page.locator('.blockCard').first()).toHaveCSS('grid-column-start', '3')
    await page.getByTitle('横屏').click()
    await expect(page.locator('.stage')).toHaveCSS('--cols', '16')
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).display.rotation).toBe(90)
    await page.getByTitle('竖屏').click()
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).display.rotation).toBe(0)
    await expect(page.locator('.blockCard').first()).toHaveCSS('grid-row-start', '2')
    await page.locator('.blockCard').nth(1).click()
    await page.getByText('固定位置', { exact: true }).click()
    const pos = await page.locator('.blockCard').nth(1).boundingBox()
    await drag(page.locator('.blockCard').nth(1), 0, -4)
    await expect(page.locator('.notice')).toContainText('固定卡片')
    expect(await page.locator('.blockCard').nth(1).boundingBox()).toMatchObject({ x: pos.x })
    await page.getByRole('button', {name: '网格设置', exact: true}).click()
    await page.getByLabel('网格行数').selectOption({label: '17 行'})
    await page.getByRole('button', {name: '应用到草稿'}).click()
    await page.getByRole('button', {name: '显示', exact: true}).click()
    await page.getByRole('button', {name: '墨黑'}).click()
    await expect(page.getByText(/未确认 GPU 合成，使用静态背景|未发现受支持的硬件解码设备/)).toBeVisible()
    await expect(page.getByLabel('设备上的 H.264 MP4 路径')).toHaveCount(0)
    await page.getByRole('button', {name:/常亮推荐/}).click()
    await expect(page.getByLabel('定时微移画面')).toBeChecked()
    await page.getByLabel('纯黑待机').fill('600')
    await page.getByLabel('空闲变暗').fill('120')
    await page.locator('input[type=file]').setInputFiles('../build/studio.png')
    await expect(page.getByLabel('壁纸路径')).toHaveValue(/wallpapers.*png$/)
    await page.getByRole('button', {name: '保存到设备'}).click()
    await expect(page.getByText('已同步')).toBeVisible()
    const display = parse(readFileSync(file, 'utf8')).display
    expect(display).toMatchObject({
      grid_rows: 17, background: '#000000', oled_shift: true, idle_dim_seconds: 120, idle_black_seconds: 600,
    })
    expect(existsSync(display.wallpaper)).toBe(true)
    await page.getByRole('button', { name: '设置', exact: true }).click()
    await page.getByLabel('按键气泡').uncheck()
    await page.getByLabel('紧凑布局').check()
    await page.getByLabel('退格和方向键快速连发').check()
    await page.getByLabel('终端字号').selectOption({ index: 7 })
    await page.getByRole('button', {name: '保存到设备'}).click()
    await expect(page.getByText('已同步')).toBeVisible()
    expect(parse(readFileSync(file, 'utf8')).display).toMatchObject({
      key_previews: false, compact_keyboard: true, fast_repeat: true, terminal_font_size: 19,
    })
    await page.reload()
    await page.getByRole('button', { name: '设置', exact: true }).click()
    await expect(page.getByLabel('按键气泡')).not.toBeChecked()
    await expect(page.getByLabel('紧凑布局')).toBeChecked()
    await page.getByRole('button', {name:'组件库', exact:true}).click()
    await page.getByRole('button', {name:'添加服务日志'}).click()
    await expect(page.getByLabel('服务地址')).toHaveValue('systemd://pulsar-collector.service')
    await page.getByRole('button', {name:'组件库', exact:true}).click()
    await page.getByRole('button', {name:'添加设置开关'}).click()
    await page.getByLabel('控制项').selectOption('show_time')
    await page.getByLabel('开启',{exact:true}).uncheck()
    await expect(page.locator('.deviceBar strong')).toHaveCount(0)
    await page.getByRole('button', {name:'组件库', exact:true}).click()
    await page.getByRole('button', {name:'添加时钟'}).click()
    await expect(page.getByRole('dialog')).toHaveCount(0)
    await page.getByRole('button', {name:'显示', exact:true}).click()
    await page.getByLabel('GPU 效果').selectOption('aurora')
    const paper=page.locator('.device canvas')
    await expect(paper).toBeVisible()
    await expect(paper).toHaveAttribute('data-renderer',/webgl2|gradient/)
    await expect(page.getByText(/未检测到 GPU 合成，将保留静态背景/)).toBeVisible()
    await page.getByRole('button', {name:'保存到设备'}).click()
    await expect(page.getByText('已同步')).toBeVisible()
    const finalDoc = parse(readFileSync(file, 'utf8'))
    expect(finalDoc.display.ambient).toBe('aurora')
    expect(finalDoc.block.at(-3)).toMatchObject({type:'journal',path:'journal'})
    expect(finalDoc.block.at(-2)).toMatchObject({type:'toggle',path:'show_time'})
    expect(finalDoc.block.at(-1).type).toBe('clock')
    expect(errors).toEqual([])
  } finally {
    app.kill()
    rmSync(dir, { force: true, recursive: true })
  }
})
