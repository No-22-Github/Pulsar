// Normalized plot coordinates shared by Qt and Studio. Bars grow from zero.
export function plotData(samples, style) {
  const values = (samples || []).filter(Number.isFinite).slice(-48)
  if (!values.length) return { points: [], low: '—', high: '—' }
  const low = Math.min(...values), high = Math.max(...values)
  const bars = style === 'bar'
  const min = bars ? Math.min(low, 0) : low
  const max = bars ? Math.max(high, 0) : high
  const y = v => max === min ? (bars ? 1 : .5) : .95 - .9 * (v - min) / (max - min)
  const points = values.map((v, i) => ({
    x: bars ? (i + .5) / values.length : values.length === 1 ? .5 : i / (values.length - 1),
    y: y(v),
  }))
  return { points, zero: bars ? y(0) : 1, low: +low.toFixed(2), high: +high.toFixed(2) }
}
