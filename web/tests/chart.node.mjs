import test from 'node:test'
import assert from 'node:assert/strict'
import { plotData } from '../src/chart.mjs'

test('flat series, gaps and one reading give finite coordinates', () => {
  assert.deepEqual(plotData([NaN, null, Infinity]).points, [])
  assert.deepEqual(plotData([0]).points, [{ x: .5, y: .5 }])
  assert.deepEqual(plotData([1,1]).points, [{x:0,y:.5},{x:1,y:.5}])
  assert.equal(plotData(Array(60).fill(2)).points.length, 48)
})
test('bars use zero as baseline and keep both signs', () => {
  const {zero, points, low, high} = plotData([-8,0,12], 'bar')
  assert.equal(low,-8)
  assert.equal(high,12)
  assert.ok(points[0].y > zero && points[1].y === zero && points[2].y < zero)
  assert.equal(plotData([0], 'bar').zero,1)
})
