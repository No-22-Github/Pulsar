import test from 'node:test'
import assert from 'node:assert/strict'
import { gauge, metricLayout, network, historyLayout } from '../src/adaptive.mjs'
import { place, overlaps } from '../src/grid.mjs'
test('dial, caption, note, and number fit the visible area', () => {
  for (const w of [48, 72, 110, 145, 180, 256, 440, 800])
    for (const h of [34, 42, 60, 90, 121, 156, 218, 370, 560])
      for (const scale of [0.75, 1, 1.5]) {
        const p = gauge(w, h, scale)
        const height =
          p.diameter + (p.caption ? p.caption + p.gap : 0) + (p.note ? p.note + p.gap : 0) + 2 * p.pad
        assert.ok(height <= h + 0.001 && p.diameter > 0)
        assert.ok(p.diameter + 2 * p.pad + (p.side ? p.gap : 0) <= w + 0.001)
        const m = metricLayout(w, h, scale)
        assert.ok(m.side || m.titleSize + m.valueSize <= h * 0.7)
      }
})
test('speed labels never overlap the chart or the other direction', () => {
  for (const w of [72, 90, 150, 180, 230, 300, 800])
    for (const h of [36, 56, 88, 120, 156, 280, 550])
      for (const scale of [0.75, 1, 1.5]) {
        const p = network(w, h, scale)
        const [a, b] = p.boxes
        assert.ok(a.x + a.w <= b.x + 0.001 || a.y + a.h <= b.y + 0.001)
        assert.ok(b.y + b.h <= h + 0.001 && b.x + b.w <= w + 0.001)
        assert.ok(p.offset + p.number * 1.24 + p.label * 1.45 <= a.h * (p.trend ? 0.57 : 1) + 0.001)
      }
})
test('small charts show readings and larger layouts gain all three plots', () => {
  assert.equal(historyLayout(90, 90).summary, true)
  assert.equal(historyLayout(180, 210).summary, false)
  assert.equal(historyLayout(410, 94).columns, 3)
  assert.equal(historyLayout(308, 200).columns, 1)
  assert.equal(historyLayout(65, 54).labels, true)
})
test('portrait towers cannot shrink an entire landscape page', () => {
  const cards = ['ring', 'metric', 'network', 'sparkline', 'history', 'icon', 'clock'].map((type, i) => ({
    type,
    id: i,
    span_col: 2,
    span_row: 22,
    row: 1 + 22 * i,
    col: 2,
  }))
  const original = structuredClone(cards)
  const cells = place(cards, 8, true)
  cells.forEach((cell, i) => {
    assert.ok(cell.span_row <= 4 && cell.col + cell.span_col - 1 <= 16)
    assert.ok(!cells.slice(i + 1).some((other) => overlaps(cell, other)))
  })
  assert.deepEqual(original, cards)
})
