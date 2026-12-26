// Run with node --test tests/studio-history.node.mjs from web/
import test from 'node:test'
import assert from 'node:assert/strict'
import { nextTick, ref } from 'vue'
import { useDraftHistory } from '../src/draftHistory.mjs'
import { duplicateBlocks, swapPages } from '../src/boardOperations.mjs'

function board() {
  const text = ref('one'),
    page = ref(1),
    selected = ref('card'),
    mode = ref('卡片')
  const history = useDraftHistory(text, page, selected, mode, (state) => {
    text.value = state.text
    selected.value = state.selected
    mode.value = state.mode
    page.value = state.page
  })
  history.reset()
  return { ...history, text, page, selected, mode }
}

test('batched mutations are one step and navigation is not a change', async () => {
  const draft = board()
  draft.page.value = 2
  draft.selected.value = 'other'
  await nextTick()
  assert.equal(draft.past.value.length, 0)
  draft.text.value = 'moved'
  draft.text.value = 'resized'
  draft.page.value = 3
  await nextTick()
  assert.equal(draft.past.value.length, 1)
  draft.step()
  await nextTick()
  assert.equal(draft.page.value, 2)
  assert.equal(draft.selected.value, 'other')
  assert.equal(draft.text.value, 'one')
  draft.step(true)
  await nextTick()
  assert.equal(draft.text.value, 'resized')
  assert.equal(draft.page.value, 3)
})

test('typing in one field merges, branching drops redo, and remote reload forgets previous revisions', async () => {
  const draft = board()
  const target = { matches: () => true }
  for (const value of ['x', 'xy', 'xyz']) {
    draft.editing({ target })
    draft.text.value = value
    await nextTick()
  }
  assert.equal(draft.past.value.length, 1)
  draft.editing({ target: { ...target } })
  draft.text.value = 'different'
  await nextTick()
  assert.equal(draft.past.value.length, 2)
  draft.step()
  await nextTick()
  assert.equal(draft.text.value, 'xyz')
  draft.text.value = 'branch'
  await nextTick()
  assert.equal(draft.future.value.length, 0)
  draft.reset(true)
  assert.equal(draft.past.value.length, 2)
  draft.text.value = 'external'
  draft.reset()
  await nextTick()
  assert.equal(draft.past.value.length, 0)
  assert.equal(draft.future.value.length, 0)
})

test('history has a bounded undo stack', async () => {
  const draft = board()
  for (let i = 0; i < 65; i++) {
    draft.text.value = String(i)
    await nextTick()
  }
  assert.equal(draft.past.value.length, 60)
})

test('a page clone retains pinning and styles, while a card copy is auto-placed', () => {
  const blocks = [
    { id: 'cpu', title: 'CPU', source: 'builtin', row: 1, col: 2, style: 'liquid', extra: { value: 4 } },
  ]
  const copy = duplicateBlocks(blocks, blocks.slice(), 2, true)[0]
  assert.equal(copy.page, 2)
  assert.equal(copy.col, 2)
  assert.equal(copy.row, 1)
  assert.equal(copy.title, 'CPU')
  assert.equal(copy.style, 'liquid')
  assert.notEqual(copy.id, blocks[0].id)
  copy.extra.value = 42
  assert.equal(blocks[0].extra.value, 4)
  const free = duplicateBlocks(blocks, [copy], 2, false)[0]
  assert.equal(free.col, undefined)
  assert.equal(free.row, undefined)
  assert.notEqual(free.id, copy.id)
  swapPages(blocks, 1, 2)
  assert.deepEqual(
    blocks.map((b) => b.page),
    [2, 1, 1],
  )
  assert.deepEqual(duplicateBlocks(blocks, [copy], 13, true), [])
  const full = Array(63).fill(copy)
  assert.deepEqual(duplicateBlocks(full, blocks, 2, true), [])
  assert.equal(full.length, 63)
})
