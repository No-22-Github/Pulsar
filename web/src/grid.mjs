// Shared by Qt Quick and Studio. Coordinates are one-based in memory and on disk.
export function overlaps(a, b) {
  return (
    a.col < b.col + b.span_col &&
    b.col < a.col + a.span_col &&
    a.row < b.row + b.span_row &&
    b.row < a.row + a.span_row
  )
}
export function size(b, columns, legacy) {
  const full = b.type === 'history' || b.type === 'network'
  return {
    span_col: legacy ? (b.span_col || 1) * 4 : b.span_col || (full ? columns : Math.floor(columns / 2)),
    span_row:
      b.span_row || (b.type === 'history' ? 11 : b.type === 'network' || b.type === 'icon' ? 2 : 4),
  }
}
export function place(cards, columns, wide = false) {
  // Reserve every pinned rectangle first, regardless of the source order.
  const cells = cards.map((b) =>
    Object.assign({ id: b.id, row: b.row || 0, col: b.col || 0 }, size(b, columns, false)),
  )
  const busy = cells.filter((b) => b.row)
  for (const cell of cells) {
    if (cell.row) continue
    let row = 1,
      col = 1
    while (true) {
      cell.row = row
      cell.col = col
      const hit = busy.find((other) => overlaps(cell, other))
      if (!hit) break
      col = hit.col + hit.span_col
      if (col + cell.span_col - 1 > columns) {
        row++
        col = 1
      }
    }
    busy.push(cell)
  }
  if (!wide) return cells
  // Preserve reading order when the second bank of columns becomes available.
  const sorted = cells.slice().sort((a, b) => a.row - b.row || a.col - b.col)
  const byId = new Map(cards.map((card) => [card.id, card]))
  const packed = place(
    sorted.map((b) => {
      const item = byId.get(b.id)
      const box = Object.assign({}, b, { row: 0, col: 0 })
      // A tall history stack can show the same three plots side by side.
      if (
        item.type === 'history' &&
        (box.span_row > box.span_col || (box.span_col === columns && box.span_row > 4))
      ) {
        box.span_col = Math.min(columns, Math.max(box.span_col, box.span_row))
        box.span_row = Math.min(4, box.span_row)
      }
      // Portrait towers make every other tile unreadable when all rows
      // must fit a single landscape viewport. Reflow only the projection.
      if (box.span_row > Math.max(4, box.span_col * 1.5)) {
        box.span_col = Math.min(columns, Math.ceil(Math.sqrt(box.span_col * box.span_row)))
        box.span_row = Math.min(box.span_col, item.type === 'network' ? 3 : 4)
      }
      return box
    }),
    columns * 2,
  )
  const projected = new Map(packed.map((cell) => [cell.id, cell]))
  return cells.map((c) => projected.get(c.id))
}

// Apply the same user scale limits as the Qt window before subtracting chrome.
export function viewport(w, h, wide, scale) {
  const width = wide ? Math.max(w, h) : Math.min(w, h)
  const height = wide ? Math.min(w, h) : Math.max(w, h)
  const zoom = Math.min(scale || 1, width / 320, height / 265)
  return { width: width / zoom, height: height / zoom }
}

// The punch hole sits at the physical top centre. Insets are in window
// pixels before dashboard zoom, so zoom changes cannot shrink the clearance.
export function cutoutArea(width, angle, inset, zoom, shift, allowSplit = true) {
  const edge = inset > 0 ? Math.ceil((inset + shift) / zoom) : 0
  const gap = Math.ceil(edge * 0.7)
  const split = !!edge && angle === 0 && allowSplit && width / 2 - 12 - gap >= 160
  return {
    left: angle === 90 ? edge : 0,
    right: angle === 270 ? edge : 0,
    top: !split && angle === 0 ? edge : 0,
    bottom: angle === 180 ? edge : 0,
    center: split ? gap : 0,
  }
}

// Mirrors src/GridDefaults.h. Always describe the canonical portrait layout.
export function recommendedGrid(screen, scale = 1) {
  if (!screen) return null
  const width = screen.width || screen.physicalWidth
  const height = screen.height || screen.physicalHeight
  if (!(width > 0 && height > 0)) return null
  const { width: w, height: h } = viewport(width, height, false, scale)
  const px = Math.min(screen.physicalWidth, screen.physicalHeight) || w
  const target = px === w && w >= 600 ? px / 135 : w / 50
  const columns = Math.max(4, Math.min(16, 2 * Math.round(target / 2)))
  const rows = Math.max(8, Math.min(40, Math.round(((h - 78) * columns) / Math.max(1, w - 24))))
  return { columns, rows }
}

export function visibleRows(wide, gridRows) {
  return wide ? Math.round(gridRows / 2) : gridRows
}

// Landscape has no vertical scroll recognizer. Fit all occupied rows even
// when the portrait grid specifies fewer visible rows than the page uses.
export function gridGap(width, height, columns, wide, gridRows, rows = 0) {
  const gap = Math.min(12, (width / columns) * 0.25)
  const count = Math.max(visibleRows(wide, gridRows), wide ? rows : 0)
  if (!count) return gap
  return Math.max(0, Math.min(gap, ((height - 8) / count) * 0.25))
}

export function rowPitch(width, height, columns, rows, wide, gridRows, gap) {
  const step = (width + gap) / columns
  if (!wide) return gridRows ? Math.max(gap + 1, (height + gap - 8) / gridRows) : step
  const fit = Math.max(0, height + gap - 8) / Math.max(1, rows, visibleRows(true, gridRows))
  return gridRows ? fit : Math.min(step, fit)
}

// Map shared edges together so adjacent pinned tiles stay adjacent. Never
// apply a partial or overlapping conversion when a one-cell tile collapses.
export function columnPlan(blocks, before, after, rescale) {
  const edge = (x) => (rescale ? Math.round((x * after) / before) : x)
  const changes = []
  // Unpinned tiles still need distinct rounding at shared edges, e.g.
  // two half-width gauges should become 4 + 3 on a seven-column grid.
  const origins = new Map()
  if (rescale && before !== after) {
    const pages = new Map()
    for (const block of blocks) {
      const page = block.page || 1
      if (!pages.has(page)) pages.set(page, [])
      pages.get(page).push(block)
    }
    for (const page of pages.values()) {
      place(page, before).forEach((cell, i) => origins.set(page[i], cell.col))
    }
  }
  for (const block of blocks) {
    const origin = (block.col || origins.get(block) || 1) - 1
    const left = edge(origin)
    const right = edge(origin + block.span_col)
    if (right > after || right <= left) return { conflict: block }
    const change = { span_col: right - left }
    if (block.col) change.col = left + 1
    changes.push(change)
  }
  return { changes }
}
