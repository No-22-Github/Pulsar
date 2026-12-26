// Keep Studio's palette and the Qt defaults in sync with Config.cpp.
export const palettes = {
  经典: {
    background: '#121212',
    surface: '#1e1e1e',
    foreground: '#ffffff',
    muted: '#aaaaaa',
    accent: '#65e3bd',
  },
  墨黑: {
    background: '#000000',
    surface: '#0d0d0d',
    foreground: '#dedede',
    muted: '#969696',
    accent: '#ffbc77',
  },
  深海: {
    background: '#08121d',
    surface: '#132435',
    foreground: '#e1f3ff',
    muted: '#97b0c5',
    accent: '#7ebfff',
  },
  松林: {
    background: '#101713',
    surface: '#1b2923',
    foreground: '#eef6e9',
    muted: '#a3bba8',
    accent: '#b3de92',
  },
}
export function declarations(css = '') {
  const result = {}
  for (const part of css.split(';')) {
    const pair = part.split(':').map((s) => s.trim())
    if (pair.length !== 2) continue
    const [key, value] = pair
    if (['color', 'background-color', 'border-color'].includes(key) && /^#[0-9a-f]{6}$/i.test(value))
      result[key] = value
    if (key === 'border-radius' && /^\d{1,2}px$/.test(value))
      result[key] = Math.min(48, parseInt(value)) + 'px'
  }
  return result
}

// Preserve unrelated declarations, including unfinished edits in the raw text field.
export function setDeclaration(css = '', key, value) {
  const rest = css
    .split(';')
    .filter((part) => part.split(':')[0].trim() !== key)
    .join(';')
    .trim()
  if (!value) return rest
  return rest + (rest ? (rest.endsWith(';') ? ' ' : '; ') : '') + key + ': ' + value + ';'
}
