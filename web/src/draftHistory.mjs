import { shallowRef, watch } from 'vue'
import { describe } from './revisions.mjs'

// Track the document only. Live readings and selection changes never consume a step.
export function useDraftHistory(text, page, selected, mode, restore) {
  const past = shallowRef([])
  const future = shallowRef([])
  const current = shallowRef(null)
  const snapshot = () => ({
    text: text.value,
    page: page.value,
    selected: selected.value,
    mode: mode.value,
  })
  let input,
    lastInput,
    lastTime = 0
  function reset(keep = false) {
    if (!keep) past.value = future.value = []
    lastInput = input = null
    current.value = { ...snapshot(), at: Date.now(), label: keep ? current.value?.label : '读取设备配置' }
  }
  function editing(event) {
    const target = event.target
    if (!target.matches('input:not([type=checkbox]):not([type=file]),textarea')) return
    input = target
    setTimeout(() => {
      if (input === target) input = null
    }, 0)
  }
  watch([text, page, selected, mode], () => {
    const prev = current.value
    if (!prev) return
    const next = snapshot()
    const time = Date.now()
    if (prev.text !== next.text) {
      if (!input || lastInput !== input || time - lastTime > 900 || !past.value.length)
        past.value = [...past.value.slice(-59), prev]
      lastInput = input
      lastTime = time
      future.value = []
      current.value = { ...next, at: time, label: describe(past.value.at(-1).text, next.text) }
    } else {
      if (next.page !== prev.page || next.selected !== prev.selected || next.mode !== prev.mode)
        lastInput = null
      current.value = { ...prev, ...next }
    }
  })
  function jump(index) {
    const rows = [...past.value, current.value, ...future.value.slice().reverse()]
    if (!rows[index] || index === past.value.length) return
    restore(rows[index])
    past.value = rows.slice(0, index)
    future.value = rows.slice(index + 1).reverse()
    current.value = rows[index]
    lastInput = input = null
  }
  function step(redo = false) {
    jump(past.value.length + (redo ? 1 : -1))
  }
  function resume(cache) {
    restore(cache.current)
    past.value = cache.past
    future.value = cache.future
    current.value = cache.current
    lastInput = input = null
  }
  function clear() {
    reset()
    current.value = { ...current.value, label: '当前配置' }
  }
  return { past, future, current, jump, step, reset, editing, resume, clear }
}

// Same tab and same authenticated session only. Prefer the latest draft over
// older snapshots when a large profile approaches the storage budget.
export function writeSession(storage, token, base, past, current, future) {
  if (!token || !current) return false
  const state = { token, base, current, past: past.slice(), future: future.slice() }
  while (true) {
    try {
      const json = JSON.stringify(state)
      if (json.length <= 1100000 || (!state.past.length && !state.future.length)) {
        storage.setItem('pulsar-edit-session', json)
        return true
      }
    } catch {
      /* retry with fewer snapshots */
    }
    if (!state.past.length && !state.future.length) return false
    if (state.past.length >= state.future.length) state.past.shift()
    else state.future.shift()
  }
}
export function readSession(storage, token) {
  try {
    const data = JSON.parse(storage.getItem('pulsar-edit-session'))
    if (
      token &&
      data?.token === token &&
      typeof data.base === 'string' &&
      Array.isArray(data.past) &&
      Array.isArray(data.future) &&
      [data.current, ...data.past, ...data.future].every((row) => typeof row?.text === 'string')
    )
      return data
    storage.removeItem('pulsar-edit-session')
  } catch {
    /* private storage disabled */
  }
  return null
}
