import { parse, stringify } from 'smol-toml'

function same(a, b) {
  if (a === b) return true
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false
  if (a instanceof Date || b instanceof Date) return String(a) === String(b)
  return (
    Array.isArray(a) === Array.isArray(b) &&
    Object.keys(a).length === Object.keys(b).length &&
    Object.keys(a).every((k) => Object.hasOwn(b, k) && same(a[k], b[k]))
  )
}
const keys = (...objects) => [...new Set(objects.flatMap((o) => Object.keys(o || {})))]
const title = (b) => b.title || b.id
export function describe(before, after) {
  try {
    const a = parse(before),
      b = parse(after)
    if (!same(a.block, b.block)) {
      const old = new Map(a.block.map((c) => [c.id, c]))
      const added = b.block.filter((c) => !old.has(c.id))
      const gone = a.block.filter((c) => !b.block.some((v) => v.id === c.id))
      if (added.length)
        return '添加' + (added.length > 1 ? ' ' + added.length + ' 张卡片' : ' · ' + title(added[0]))
      if (gone.length)
        return '移除' + (gone.length > 1 ? ' ' + gone.length + ' 张卡片' : ' · ' + title(gone[0]))
      const changed = b.block.filter((c) => !same(old.get(c.id), c))
      if (!changed.length) return '调整卡片顺序'
      if (changed.length > 1) return '调整 ' + changed.length + ' 张卡片'
      const c = changed[0],
        prev = old.get(c.id)
      if (c.title !== prev.title) return '重命名 · ' + title(c)
      if (c.span_col !== prev.span_col || c.span_row !== prev.span_row) return '调整大小 · ' + title(c)
      if (c.page !== prev.page || c.row !== prev.row || c.col !== prev.col) return '移动 · ' + title(c)
      return '编辑 · ' + title(c)
    }
    if (!same(a.source, b.source)) return '修改数据源'
    const k = keys(a.display, b.display).find((k) => !same(a.display?.[k], b.display?.[k]))
    return (
      {
        rotation: '切换方向',
        page_titles: '调整页面',
        grid_columns: '调整网格',
        grid_rows: '调整网格',
        ambient: '更换动态背景',
        wallpaper: '更换壁纸',
        theme: '切换主题',
      }[k] || '调整设置'
    )
  } catch {
    return '编辑配置'
  }
}

// Collections use stable IDs. When both sides reorder or change membership,
// refuse to guess insertion order. Never include source values in errors.
export function mergeBoards(baseText, localText, remoteText) {
  const conflicts = []
  function merge(base, local, remote, label, collection) {
    if (label === '显示' && base === undefined && local && remote) base = {}
    if (same(local, remote) || same(base, local)) return remote
    if (same(base, remote)) return local
    if (collection && [base, local, remote].every(Array.isArray)) {
      const id = collection === 'block' ? 'id' : 'name'
      const ids = (a) => a.map((v) => v[id])
      const order = merge(ids(base), ids(local), ids(remote), label + '顺序')
      const items = new Map()
      for (const key of new Set([...ids(base), ...ids(local), ...ids(remote)])) {
        const [a, b, c] = [base, local, remote].map((rows) => rows.find((v) => v[id] === key))
        items.set(key, merge(a, b, c, label + ' ' + key))
      }
      return order.map((key) => items.get(key))
    }
    if (
      [base, local, remote].every(
        (v) => v && typeof v === 'object' && !Array.isArray(v) && !(v instanceof Date),
      )
    ) {
      const out = Object.create(null)
      for (const k of keys(remote, local, base)) {
        const name = label ? label + ' · ' + k : { block: '卡片', source: '数据源', display: '显示' }[k] || k
        const get = (obj) => (Object.hasOwn(obj, k) ? obj[k] : undefined)
        const value = merge(
          get(base),
          get(local),
          get(remote),
          name,
          !label && ['source', 'block'].includes(k) ? k : null,
        )
        if (value !== undefined) out[k] = value
      }
      return out
    }
    conflicts.push(label)
    return remote
  }
  const data = merge(parse(baseText), parse(localText), parse(remoteText), '')
  return {
    conflicts,
    text: conflicts.length ? null : same(data, parse(remoteText)) ? remoteText : stringify(data),
  }
}
