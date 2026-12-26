import test from 'node:test'
import assert from 'node:assert/strict'
import { segments, status } from '../src/health.mjs'

test('raw readings, including zero, use strict limits and yield to stale/error states', () => {
  const rule = { alert_below: 0, alert_above: 5 }
  for (const b of [rule, { limits: rule }]) {
    assert.equal(status(b, { number: 0 }), '')
    assert.equal(status(b, { number: 5 }), '')
    assert.equal(status(b, { number: -1 }), '低于下限')
    assert.equal(status(b, { number: 5.01, text: '5.0' }), '高于上限')
    assert.equal(status(b, { number: 6, stale: true }), '数据过期')
    assert.equal(status(b, { error: 'No sample' }), '获取失败')
    assert.equal(status(b, {}), '')
  }
})

test('history preserves elapsed time and breaks across missed samples', () => {
  const data = {
    start: 100, end: 200, gap: 6, min: 9, max: 9,
    times: [101, 104, 185], values: [9, 9, 9],
  }
  const lines = segments(data, 108, 60)
  assert.deepEqual(lines.map(l => l.length), [2, 1])
  assert.deepEqual(lines[1][0], {x: 89, y: 30, i: 2})
  assert.deepEqual(segments({}, 108, 60), [])
})
