// Run with node --test tests/grid.node.mjs from web/
import test from 'node:test'
import assert from 'node:assert/strict'
import {
  columnPlan,
  cutoutArea,
  gridGap,
  overlaps,
  place,
  recommendedGrid,
  rowPitch,
  visibleRows
} from '../src/grid.mjs'

test('grid recommendation is orientation independent and prefers scaled logical dimensions', () => {
  for (const [width, height, columns, rows] of [
    [1080, 2400, 8, 18],
    [720, 1280, 6, 10],
    [1440, 3200, 10, 22],
    [420, 940, 8, 17]
  ]) {
    assert.deepEqual(recommendedGrid({ width, height }), { columns, rows })
    assert.deepEqual(recommendedGrid({ width: height, height: width }), { columns, rows })
    assert.deepEqual(recommendedGrid({ physicalWidth: width, physicalHeight: height }), { columns, rows })
  }
  assert.deepEqual(
    recommendedGrid({ width: 420, height: 940, physicalWidth: 1440, physicalHeight: 3200 }),
    { columns: 8, rows: 17 }
  )
  assert.equal(recommendedGrid({}), null)
})

test('manual rows fit the available space and leave room for cell content in both orientations', () => {
  for (const wide of [true, false]) {
    const width = wide ? 740 : 296
    const height = wide ? 213 : 660
    for (let gridRows = 4; gridRows <= 40; gridRows++) {
      const columns = wide ? 8 : 4
      const gap = gridGap(width, height, columns, wide, gridRows)
      const step = rowPitch(width, height, columns, wide ? visibleRows(wide, gridRows) : 99, wide, gridRows, gap)
      assert.ok(step - gap > 1)
      assert.ok(Math.abs(visibleRows(wide, gridRows) * step - gap + 8 - height) < 1e-8)
      assert.equal(rowPitch(width, height, columns, 1, wide, gridRows, gap), step)
    }
  }
})

test('legacy profiles retain square rows and auto-fit wide layouts', () => {
  assert.equal(rowPitch(388, 700, 8, 12, false, 0, 12), 50)
  assert.equal(rowPitch(788, 300, 16, 12, true, 0, 12), 304 / 12)
  assert.equal(rowPitch(788, 300, 16, 5, true, 0, 12), 50)
})

test('resizing columns leaves source blocks untouched and keeps pinned edges aligned', () => {
  const blocks = [
    { id: 'a', col: 1, row: 1, span_col: 4, span_row: 3 },
    { id: 'b', col: 5, row: 1, span_col: 4, span_row: 3 },
    { id: 'c', span_col: 8, span_row: 2 }
  ]
  assert.equal(columnPlan(blocks, 8, 6, false).conflict, blocks[1])
  for (let columns = 4; columns <= 16; columns++) {
    const plan = columnPlan(blocks, 8, columns, true)
    const result = blocks.map((block, i) => ({ ...block, ...plan.changes[i] }))
    assert.equal(result[0].col + result[0].span_col, result[1].col)
    assert.equal(result[1].col + result[1].span_col - 1, columns)
    assert.equal(result[2].span_col, columns)
    assert.equal(result[2].col, undefined)
    for (const wide of [true, false]) {
      const placed = place(result, columns, wide)
      placed.forEach((b, i) => assert.ok(!placed.slice(i + 1).some((other) => overlaps(b, other))))
    }
  }
  assert.equal(blocks[1].col, 5)
  assert.equal(blocks[2].span_col, 8)
  const tiny = { col: 2, row: 3, span_col: 1, span_row: 1 }
  assert.equal(columnPlan([...blocks, tiny], 8, 4, true).conflict, tiny)
})

test('odd column counts round neighboring automatic tiles together on each page', () => {
  const blocks = [1, 2, 1, 2].map((page, id) => ({ page, id, span_col: 4, span_row: 4 }))
  assert.deepEqual(
    columnPlan(blocks, 8, 7, true).changes,
    [4, 4, 3, 3].map((span_col) => ({ span_col }))
  )
})

test('default history fits beside the network card in a rotated 8 by 17 grid', () => {
  const cards = [
    ...[1, 2, 3, 4].map((id) => ({ id, type: 'ring', span_col: 4, span_row: 4 })),
    { id: 5, type: 'network', span_col: 8, span_row: 2 },
    { id: 6, type: 'history', span_col: 8, span_row: 7 }
  ]
  const wide = place(cards, 8, true)
  assert.ok(wide.every((cell) => cell.row + cell.span_row - 1 <= visibleRows(true, 17)))
  assert.equal(place(cards, 8, false).at(-1).span_row, 7)
})

test('dense landscape pages fit without scrolling, including fixed grids', () => {
  for (const n of [8, 17, 32, 64]) for (const fixed of [0, 4, 17, 40]) {
    const gap = gridGap(900, 315, 16, true, fixed, n)
    const pitch = rowPitch(900, 315, 16, n, true, fixed, gap)
    assert.ok(n * pitch - gap + 8 <= 315 + 1e-6)
    assert.ok(pitch > gap)
  }
})

test('camera edge follows physical rotation, zoom and OLED drift', () => {
  assert.deepEqual(cutoutArea(941,90,44,1,1),{left:45,top:0,bottom:0,right:0,center:0})
  assert.equal(cutoutArea(941,270,44,1,1).right,45)
  assert.equal(cutoutArea(424,180,44,1,1).bottom,45)
  assert.equal(cutoutArea(424,0,44,1,1).center,32)
  assert.equal(cutoutArea(424,0,44,1,1,false).top,45)
  assert.equal(cutoutArea(320,0,44,1.25,1).top,36)
  assert.equal(cutoutArea(424,0,0,1,4).center,0)
})
