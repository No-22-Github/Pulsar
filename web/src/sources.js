export function sourceProblem(s, sources) {
  if (!/^[a-zA-Z0-9_-]{1,64}$/.test(s.name)) return '名称限 1–64 位字母、数字、下划线或短横线'
  if (sources.some((other) => other !== s && other.name === s.name)) return '名称已存在'
  if (!Number.isInteger(s.interval ?? 10) || s.interval < 1 || s.interval > 86400)
    return '间隔应为 1–86400 秒的整数'
  if (!s.url?.trim()) return '请填写地址，或删除未使用的数据源'
  if (
    s.url === 'builtin://system' ||
    /^systemd:\/\/[A-Za-z0-9_][A-Za-z0-9_.@-]{0,120}\.service$/.test(s.url)
  )
    return ''
  if (/^https?:\/\/[^\s/]/i.test(s.url)) {
    try {
      const url = new URL(s.url)
      if (url.hostname && !url.username && !url.password && !/\s/.test(s.url)) return ''
    } catch {
      /* Display the same guidance for malformed addresses. */
    }
  }
  return '请使用 HTTP(S) 地址、systemd://名称.service 或 builtin://system'
}
