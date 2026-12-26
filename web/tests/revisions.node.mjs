import test from 'node:test'
import assert from 'node:assert/strict'
import { mergeBoards } from '../src/revisions.mjs'
import { parse, stringify } from 'smol-toml'
import { writeSession, readSession } from '../src/draftHistory.mjs'

const base = {
  display: { scale: 1 },
  block: [
    { id: 'cpu', title: 'CPU', col: 1 },
    { id: 'mem', title: 'MEM' },
  ],
}
const combine = (left, right) => mergeBoards(stringify(base), stringify(left), stringify(right))
test('merge settings, reorder and independent edits by ID', () => {
  const a = structuredClone(base),
    b = structuredClone(base)
  a.block[0].col = 2
  b.display.scale = 2
  b.block[0].title = 'Temperature'
  b.block.reverse()
  const result = combine(a, b)
  assert.deepEqual(result.conflicts, [])
  assert.equal(parse(result.text).display.scale, 2)
  assert.deepEqual({ ...parse(result.text).block[1] }, { id: 'cpu', title: 'Temperature', col: 2 })
})
test('never silently discard conflicting edits, removal or ordering', () => {
  const a = structuredClone(base),
    b = structuredClone(base)
  a.block[0].title = 'Changed'
  b.block[0].title = 'Other'
  assert.equal(combine(a, b).text, null)
  b.block.shift()
  assert.equal(combine(a, b).text, null)
  a.block.reverse()
  assert.ok(combine(a, b).conflicts.length)
})
test('session cache respects token and retains newest states under storage pressure', () => {
  let data
  const storage = {
    setItem(_, value) {
      if (value.length > 310) throw Error('full')
      data = value
    },
    getItem() {
      return data
    },
    removeItem() {
      data = null
    },
  }
  const past = Array.from({ length: 40 }, (_, i) => ({ text: String(i) }))
  assert.ok(writeSession(storage, 'owner', 'initial', past, { text: 'current' }, []))
  assert.equal(readSession(storage, 'owner').past.at(-1).text, '39')
  assert.equal(readSession(storage, 'other'), null)
  assert.equal(data, null)
})
