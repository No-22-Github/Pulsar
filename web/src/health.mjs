// Qt receives a normalized card, Studio edits the original TOML fields.
export function status(card, value) {
  if (!value || card.type === 'clock' || card.type === 'icon') return ''
  if (value.actionError) return '操作未确认'
  if (value.stale) return '数据过期'
  if (value.error) return '获取失败'
  const rule = card.limits || card
  if (Number.isFinite(value.number)) {
    if (Number.isFinite(rule.alert_below) && value.number < rule.alert_below) return '低于下限'
    if (Number.isFinite(rule.alert_above) && value.number > rule.alert_above) return '高于上限'
  }
  return ''
}

export function segments(data, width, height) {
  if (!data?.times?.length) return []
  const span = data.max - data.min
  const lines = []
  data.times.forEach((time, i) => {
    if (!i || time - data.times[i - 1] > data.gap) lines.push([])
    const x = 4 + ((time - data.start) * (width - 8)) / (data.end - data.start)
    const y = span ? 6 + ((data.max - data.values[i]) * (height - 12)) / span : height / 2
    lines[lines.length - 1].push({ x, y, i })
  })
  return lines
}

export function serviceLabel(row) {
  if (row.error || row.stale) return '状态未知'
  return ({ active:'运行中', inactive:'已停止', failed:'启动失败', activating:'启动中', deactivating:'停止中', reloading:'重载中' })[row.text] || row.text || '读取中'
}

export function duration(seconds) {
  if (seconds == null) return '—'
  const pad = n => String(Math.floor(n)%60).padStart(2,'0')
  return seconds >= 86400 ? Math.floor(seconds/86400)+'天 '+Math.floor(seconds/3600)%24+'时'
    : Math.floor(seconds/3600)+':'+pad(seconds/60)+':'+pad(seconds)
}
