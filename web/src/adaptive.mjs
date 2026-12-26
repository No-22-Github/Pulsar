// Coordinates in logical pixels, shared by Qt Quick and the Studio preview.
export function speed(value) {
  if (value == null || !Number.isFinite(value)) return '—'
  if (value < 1) return Math.round(value * 1024) + ' B/s'
  const units = ['KiB/s', 'MiB/s', 'GiB/s', 'TiB/s']
  let i = 0
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024
    i++
  }
  return value.toFixed(value >= 100 ? 0 : 1) + ' ' + units[i]
}

export function network(w, h, scale = 1) {
  const strip = w >= 306 && w >= h * 2.65
  const side = strip || (w >= 130 && w >= h * 1.52) || (w >= 248 && w >= h)
  const pad = Math.round(Math.min(18, w * 0.085, h * 0.095))
  const width = Math.max(1, w - 2 * pad)
  const height = Math.max(1, h - 2 * pad)
  const titleSize = Math.max(9, Math.min(18 * scale, w * 0.108, h * 0.155))
  const title = strip || (h >= (side ? 88 : 122) && w >= 84)
  const head = title && !strip ? Math.round(titleSize * 1.55) : 0
  const start = strip ? Math.round(width * 0.3) : 0
  const gap = side ? Math.min(14, width * 0.05) : 0
  const boxW = side ? (width - start - gap) / 2 : width
  const boxH = side ? height - head : (height - head) / 2
  const trend = boxH >= Math.max(72, 64 * scale) && boxW >= 65
  const labels = boxH >= 36 && boxW >= 60
  const preferred = Math.max(6, Math.min(42 * scale, boxW * 0.155, boxH * (labels ? 0.39 : 0.62)))
  const caption = labels ? Math.min(14 * scale, Math.max(9, preferred * 0.64)) : 0
  // The two lines share the space remaining above the trend, even at 150%.
  const available = boxH * (trend ? 0.57 : 1)
  const fit = Math.min(1, available / (preferred * 1.24 + caption * 1.45))
  const number = preferred * fit
  const label = caption * fit
  const offset = Math.max(0, (available - number * 1.24 - label * 1.45) / 2)
  return {
    side,
    strip,
    title,
    titleSize,
    pad,
    titleW: strip ? start - 5 : width,
    head,
    trend,
    label,
    number,
    offset,
    boxes: [0, 1].map((i) => ({
      x: pad + start + (side ? i * (boxW + gap) : 0),
      y: pad + head + (side ? 0 : i * boxH),
      w: boxW,
      h: boxH,
    })),
  }
}

// Leave enough space for readable axes before splitting into three columns.
export function historyLayout(width, height, scale = 1) {
  const pad = Math.round(Math.min(16, width * 0.07, height * 0.07))
  const gap = Math.round(Math.min(12, height * 0.028, width * 0.045))
  const inner = width - 2 * pad
  const columns = inner >= 250 && width >= 1.8 * height ? 3 : 1
  const titleSize = Math.round(Math.min(16, Math.max(12, height * 0.07)) * scale)
  const title = height >= (columns === 3 ? 76 : 122) * Math.max(1, scale) && width >= 90
  const columnGap = Math.min(16, Math.round(width * 0.04))
  const chartWidth = (inner - (columns - 1) * columnGap) / columns
  const chartHeight =
    (height - 2 * pad - (title ? titleSize * 1.3 + gap : 0) - (columns === 1 ? 2 * gap : 0)) /
    (columns === 1 ? 3 : 1)
  const summary = chartHeight < Math.max(27, 30 * scale) || chartWidth < 60
  return {
    pad,
    gap,
    columnGap,
    columns,
    title,
    titleSize,
    summary,
    short: chartWidth < 152 * Math.max(1, scale),
    values: chartWidth >= 104 * scale || summary,
    labels: true,
    compact: chartHeight < 105 * scale || chartWidth < 132 * scale,
  }
}

export function reading(key, info, width) {
  if (key !== 'rx') return info[key] == null ? '—' : Math.round(info[key]) + '%'
  return width >= 218 ? '↓ ' + speed(info.rx) + '   ↑ ' + speed(info.tx) : '↓ ' + speed(info.rx)
}

// In a narrow tile the caption fits beneath the dial. A horizontal tile
// moves both caption and annotation into a separate column.
export function gauge(w, h, scale = 1) {
  const pad = Math.min(20, w * 0.07, h * 0.085)
  const gap = Math.min(14, w * 0.06, h * 0.06)
  const side = w >= 96 && w > h * 1.52
  const extra = side ? h >= 62 * scale && w >= 145 : h >= 128 * scale && w >= 82
  const inside = !side && (Math.min(w, h) >= 108 || h < 54 || w < 55)
  const caption = inside || side ? 0 : Math.min(18 * scale, h * 0.22)
  const note = !side && extra ? Math.min(20 * scale, h * 0.18) : 0
  const diameter = Math.max(
    1,
    Math.min(
      248,
      (w - 2 * pad) * (side ? 0.44 : 1),
      h - 2 * pad - caption - note - (note ? gap : 0) - (caption ? gap : 0),
    ),
  )
  return { side, extra, inside, diameter, gap, pad, caption, note }
}

export function metricLayout(w, h, scale = 1) {
  const side = w >= 152 && w > 2.65 * h
  const pad = Math.min(18, w * 0.075, h * 0.1)
  const titleSize = Math.max(6, Math.min(18 * scale, h * (side ? 0.44 : 0.2), w * 0.13))
  const valueSize = Math.max(8, Math.min(58 * scale, h * (side ? 0.55 : 0.33), w * 0.24))
  return { side, pad, titleSize, valueSize }
}
