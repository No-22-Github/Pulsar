<script setup>
import { nextTick, provide, ref, computed, onMounted, onUnmounted, watch } from 'vue'
import { parse, stringify } from 'smol-toml'
import {
  History,
  ScrollText,
  ToggleRight,
  Search,
  Maximize2,
  Minimize2,
  X,
  PanelLeft,
  PanelRight,
  Keyboard,
  Orbit,
  Clock3,
  Activity,
  Copy,
  Undo2,
  Redo2,
  Plus,
  GripVertical,
  Smartphone,
  RectangleHorizontal,
  RefreshCw,
  Trash2,
  ChevronUp,
  ChevronDown,
  Download,
  CircleGauge,
  ChartLine,
  Network,
  SquareTerminal,
  Hash,
  CodeXml,
} from 'lucide-vue-next'
import { useDraftHistory, writeSession, readSession } from './draftHistory.mjs'
import { mergeBoards } from './revisions.mjs'
import HistoryDialog from './HistoryDialog.vue'
import { newId, duplicateBlocks, swapPages } from './boardOperations.mjs'
import WidgetLibrary from './WidgetLibrary.vue'
import DeviceHealth from './DeviceHealth.vue'
import ControlEditor from './ControlEditor.vue'
import DeviceTrend from './DeviceTrend.vue'
import PageTools from './PageTools.vue'
import ConfigDialog from './ConfigDialog.vue'
import SourceDialog from './SourceDialog.vue'
import { sourceProblem } from './sources.js'
import Appearance from './Appearance.vue'
import GridSettings from './GridSettings.vue'
import { status as cardStatus } from './health.mjs'
import GridEditor from './GridEditor.vue'
import { place, overlaps, size } from './grid.mjs'

const token = location.hash.slice(1) || sessionStorage.getItem('studio')
if (token) {
  sessionStorage.setItem('studio', token)
  history.replaceState(null, '', location.pathname)
}
const doc = ref(),
  values = ref({}),
  selected = ref(''),
  page = ref(1)
const wide = computed(() => (doc.value?.display.rotation || 0) % 180 !== 0)
const dialog = ref('')
const mobileNav = ref(false)
const focusMode = ref(false),
  hideLeft = ref(false),
  hideRight = ref(false)
const query = ref(''),
  searchBox = ref(null)
const cached = ref(true),
  restored = ref(false)
const matches = computed(() => {
  const q = query.value.trim().toLowerCase()
  return q
    ? doc.value.block.filter((b) =>
        [b.title, b.path, b.source, b.id].some((v) => v?.toLowerCase().includes(q)),
      )
    : cards.value
})
function selectMatch(b) {
  mobileNav.value = false
  page.value = b.page || 1
  locate(b)
}
function search() {
  mobileNav.value = true
  hideLeft.value = focusMode.value = false
  nextTick(() => searchBox.value?.select())
}
const fieldSource = ref(null)
const savedSources = ref([])
const savedSeries = ref(new Map())
function seriesKey(b) {
  const url = doc.value.source.find((s) => s.name === b.source)?.url
  return JSON.stringify([url, b.path, b.type === 'plugin:docker'])
}
// Never label the device's old series with an unsaved field or source URL.
const previewValues = computed(() => {
  const rows = { ...values.value }
  for (const b of doc.value.block) if (savedSeries.value.get(b.id) !== seriesKey(b)) delete rows[b.id]
  return rows
})
const replacePath = ref(false)
function openFields(existing = null, single = false) {
  fieldSource.value = existing
  replacePath.value = single
  dialog.value = 'source'
}
const fieldSourceSaved = computed(
  () =>
    fieldSource.value &&
    savedSources.value.some((s) => s.name === fieldSource.value.name && s.url === fieldSource.value.url),
)
function readFields(name, refresh) {
  return request('?fields=' + encodeURIComponent(name), refresh ? '' : undefined)
}
async function orient(horizontal) {
  if (wide.value === horizontal || saving.value || conflict.value) return
  const instant = !dirty.value
  const angle = doc.value.display.rotation || 0
  doc.value.display.rotation = (angle >= 180 ? 180 : 0) + (horizontal ? 90 : 0)
  if (instant) await sync(true)
}
const mode = ref('卡片'),
  raw = ref(''),
  baseline = ref(''),
  original = ref('')
const online = ref(false),
  conflict = ref(false),
  saving = ref(false),
  error = ref('')
const seconds = ref(3600),
  timeline = ref(null),
  refreshing = ref(false)
let version = '',
  timer,
  dragged,
  polling = false
const plugins = ref({})
const types = computed(() => ({
  metric: '数值',
  sparkline: '迷你趋势',
  clock: '本地时钟',
  ring: '百分比环',
  network: '网络流量',
  history: '系统历史',
  icon: '快捷方式',
  journal: '服务日志',
  toggle: '设置开关',
  service: '服务控制',
  http_switch: 'HTTP 开关',
  ...Object.fromEntries(Object.entries(plugins.value).map(([key, p]) => [key, p.title])),
}))
const icons = {
  'plugin:chart': Activity,
  'plugin:docker': SquareTerminal,
  metric: Hash,
  sparkline: Activity,
  clock: Clock3,
  ring: CircleGauge,
  network: Network,
  history: ChartLine,
  icon: SquareTerminal,
  journal: ScrollText,
  toggle: ToggleRight,
  service: SquareTerminal,
  http_switch: ToggleRight,
}
const styles = { solid: '纯色', gradient: '渐变', frost: '毛玻璃', liquid: '液态玻璃' }
const cards = computed(() => doc.value?.block.filter((b) => (b.page || 1) === page.value) || [])
const card = computed(() => cards.value.find((b) => b.id === selected.value))
const columns = computed(() => doc.value.display.grid_columns)
const position = computed(() => place(cards.value, columns.value).find((c) => c.id === selected.value))
function unpin(b) {
  delete b.row
  delete b.col
}
function autoArrange() {
  cards.value.forEach(unpin)
  error.value = ''
}
function togglePin() {
  error.value = ''
  if (card.value.row) unpin(card.value)
  else update(position.value)
}
function deleteSource(i) {
  doc.value.source.splice(i, 1)
  error.value = ''
}
const device = ref({})
const frames = ref({})
const video = ref({})
const preferences = ref(null)
const fonts = ref([]),
  screen = ref({})
provide(
  'pulsarDisplay',
  computed(() => doc.value?.display || {}),
)
async function upload(file) {
  const res = await fetch('/wallpaper', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + token },
    body: file,
  })
  if (!res.ok) throw Error('上传失败，请使用 8 MB 以内、2400 万像素以内的 PNG 或 JPEG')
  return (await res.json()).path
}
function changePage(n) {
  unpin(card.value)
  card.value.page = n
  page.value = n
}
function invalid() {
  error.value = '这个位置已有固定卡片，请换一个位置或先解除固定。'
}
function update(c) {
  const b = card.value
  if (!b || b.id !== c.id) return
  if (c.col + c.span_col - 1 > columns.value) {
    error.value = '卡片超出了右边界，请减小宽度或向左移动。'
    return
  }
  if (cards.value.some((other) => other !== b && other.row && overlaps(other, c))) return invalid()
  Object.assign(b, c)
  error.value = ''
}
// Polling can rerender the inspector between the input and change events.
const dimensions = ref({})
watch(selected, () => {
  dimensions.value = {}
})
function field(e, k) {
  if (!(k in dimensions.value)) return
  delete dimensions.value[k]
  const n = Number(e.target.value)
  if (n && e.target.validity.valid) update({ ...position.value, [k]: n })
  e.target.value = position.value[k]
}
const workspace = ref(null)
const roomy = ref(false)
const workspaceObserver = new ResizeObserver(([e]) => (roomy.value = e.contentRect.width >= 940))
watch(workspace, (el) => {
  workspaceObserver.disconnect()
  if (el) workspaceObserver.observe(el)
})
onUnmounted(() => workspaceObserver.disconnect())
const sidePage = computed(() => (page.value === count.value ? 1 : page.value + 1))
const issues = computed(() => doc.value.block.filter((b) => cardStatus(b, previewValues.value[b.id])).length)
const count = computed(() => Math.max(1, ...doc.value.block.map((b) => b.page || 1)))
const source = computed(() => doc.value.source.find((s) => s.name === card.value?.source))
const local = computed(() => source.value?.url === 'builtin://system')
const text = computed(() =>
  !doc.value ? '' : JSON.stringify(doc.value) === baseline.value ? raw.value : stringify(doc.value),
)
const invalidSource = computed(() => doc.value?.source.find((s) => sourceProblem(s, doc.value.source)))
const dirty = computed(() => !!doc.value && text.value !== original.value)
let refreshEpoch = 0
async function refreshCard() {
  if (!card.value || dirty.value || locked.value || refreshing.value) return
  refreshEpoch++
  refreshing.value = true
  error.value = ''
  const start = version
  try {
    const result = await request('?refresh=' + encodeURIComponent(card.value.id), '')
    if (start === version) values.value = result.values
  } catch (e) {
    error.value = e.message
  } finally {
    refreshing.value = false
  }
}
async function request(query = '', data, revision = version) {
  const res = await fetch('/api' + query, {
    method: data === undefined ? 'GET' : 'POST',
    headers: { Authorization: 'Bearer ' + token, 'X-Revision': revision },
    body: data,
  })
  if (res.status === 403) throw Error('请通过设备提供的完整链接重新打开 Studio')
  if (res.status === 409) {
    conflict.value = true
    throw Error('设备配置已更新。可以合并修改，或导出草稿后读取设备版本。')
  }
  if (!res.ok) throw Error((await res.text()) || '连接失败')
  online.value = true
  return res.json()
}
function setDraft(value) {
  const config = parse(value)
  config.display ??= {}
  const legacy =
    !config.display.grid_columns && !config.block.some((b) => b.row || b.col || b.span_row || b.span_col > 2)
  config.display.grid_columns ??= 8
  for (const b of config.block) Object.assign(b, size(b, config.display.grid_columns, legacy))
  doc.value = config
  baseline.value = JSON.stringify(config)
  raw.value = value
  if (page.value > count.value) page.value = 1
  selected.value = card.value?.id || cards.value[0]?.id
}
function load(result, keepHistory) {
  const initial = !doc.value
  const previous = initial ? readSession(sessionStorage, token) : null
  const unchanged = !initial && result.revision === version && !dirty.value
  device.value = { ...result.device, received: performance.now() }
  frames.value = result.frames || {}
  video.value = result.video || {}
  preferences.value = result.preferences
  plugins.value = result.plugins || {}
  fonts.value = result.fonts || []
  screen.value = result.screen || {}
  setDraft(result.config)
  savedSources.value = doc.value.source.map((s) => ({ ...s }))
  savedSeries.value = new Map(doc.value.block.map((b) => [b.id, seriesKey(b)]))
  timeline.value = null
  original.value = result.config
  version = result.revision
  values.value = result.values
  conflict.value = false
  reset(keepHistory || unchanged)
  if (previous && (previous.base === result.config || previous.base !== previous.current.text)) {
    try {
      resume(previous)
      restored.value = previous.base !== previous.current.text
      if (previous.base !== result.config) {
        original.value = previous.base
        conflict.value = true
      }
    } catch {
      setDraft(result.config)
      reset()
    }
  }
}
async function applyRaw(value) {
  await request('?validate=1', value)
  setDraft(value)
  error.value = ''
}
async function sync(save = false) {
  if (save && conflict.value) return
  if (save && invalidSource.value) {
    mode.value = '数据源'
    error.value = invalidSource.value.name + ' · ' + sourceProblem(invalidSource.value, doc.value.source)
    return
  }
  if (saving.value || (!save && dirty.value && !confirm('放弃未保存的修改，读取设备配置？'))) return
  saving.value = true
  error.value = ''
  try {
    const result = await request('', save ? text.value : undefined)
    restored.value = false
    load(result, save)
  } catch (e) {
    if (e.message.startsWith('Unsupported source URL:')) {
      mode.value = '数据源'
      error.value = '请检查数据源 ' + e.message.split(': ')[1] + ' 的地址'
    } else error.value = e.message
  } finally {
    saving.value = false
  }
}
async function mergeChanges() {
  if (saving.value) return
  saving.value = true
  error.value = ''
  try {
    const remote = await request()
    const merged = mergeBoards(original.value, text.value, remote.config)
    if (merged.conflicts.length) {
      error.value = '两边都改了 ' + merged.conflicts.slice(0, 3).join('、') + '。可撤销相关修改后再合并。'
      return
    }
    await request('?validate=1', merged.text, remote.revision)
    load(remote, false)
    if (merged.text !== remote.config) {
      setDraft(merged.text)
      restored.value = false
    }
  } catch (e) {
    error.value = e.message
  } finally {
    saving.value = false
  }
}
async function poll() {
  if (!doc.value || saving.value || refreshing.value || polling) return
  polling = true
  const id = card.value?.id,
    epoch = refreshEpoch,
    time = seconds.value,
    start = version
  try {
    const result = await request(
      '?live=1' + (id ? '&history=' + encodeURIComponent(id) + '&seconds=' + time : ''),
    )
    if (start !== version || saving.value || refreshing.value || epoch !== refreshEpoch) return
    if (result.revision !== version) {
      if (dirty.value || dialog.value || conflict.value) conflict.value = true
      else await sync()
      return
    }
    if (result.screen) screen.value = result.screen
    device.value = { ...result.device, received: performance.now() }
    frames.value = result.frames || {}
    video.value = result.video || {}
    values.value = result.values
    if (id === card.value?.id && time === seconds.value) timeline.value = result.timeline || null
  } catch (e) {
    online.value = false
    if (e.message.includes('Studio')) error.value = e.message
  } finally {
    polling = false
  }
}
watch([selected, seconds], () => {
  timeline.value = null
  poll()
})
function guard(e) {
  if (dirty.value || (dialog.value && !['history', 'keys', 'library'].includes(dialog.value))) {
    e.preventDefault()
    e.returnValue = true
  }
}
onMounted(async () => {
  window.addEventListener('beforeunload', guard)
  window.addEventListener('keydown', shortcut)
  await sync()
  await poll()
  timer = setInterval(poll, 3000)
})
onUnmounted(() => {
  clearInterval(timer)
  window.removeEventListener('beforeunload', guard)
  window.removeEventListener('keydown', shortcut)
})
function tab(next) {
  mode.value = next
  error.value = ''
}
const editor = ref(null)
const { past, future, current, step, reset, editing, resume, clear, jump } = useDraftHistory(
  text,
  page,
  selected,
  mode,
  (state) => {
    dragged = null
    query.value = ''
    dimensions.value = {}
    page.value = state.page
    selected.value = state.selected
    mode.value = state.mode
    setDraft(state.text)
    error.value = ''
    revealSelection()
  },
)
const locked = computed(() => !doc.value || saving.value || conflict.value || !!dialog.value)
const historyRows = computed(() => [...past.value, current.value, ...future.value.slice().reverse()])
const historyLocked = computed(() => !doc.value || saving.value || !!dialog.value)
watch(
  [current, original],
  () => {
    cached.value = writeSession(
      sessionStorage,
      token,
      original.value,
      past.value,
      current.value,
      future.value,
    )
  },
  { flush: 'post' },
)
function jumpTo(i) {
  dialog.value = ''
  jump(i)
}
function clearSteps() {
  if (confirm('清空本标签页的撤销和重做记录？当前草稿会保留。')) clear()
}
function shortcut(event) {
  if (event.isComposing || event.altKey) return
  if (historyLocked.value) {
    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 's') event.preventDefault()
    return
  }
  const key = event.key.toLowerCase()
  const mod = event.metaKey || event.ctrlKey
  const input = event.target.isContentEditable || event.target.closest?.('input, textarea, select')
  if (mod && key === 's') {
    event.preventDefault()
    if (input) event.target.blur()
    if (dirty.value && !conflict.value) sync(true)
    return
  }
  if (key === 'escape') {
    editor.value?.cancel()
    mobileNav.value = false
    focusMode.value = false
    query.value = ''
    event.target.blur?.()
    return
  }
  if (input) return
  if (focusMode.value && ['arrowleft', 'arrowright'].includes(key)) {
    event.preventDefault()
    go(Math.max(1, Math.min(count.value, page.value + (key === 'arrowleft' ? -1 : 1))))
    return
  }
  if (mod && (key === 'z' || key === 'y')) {
    event.preventDefault()
    step(event.shiftKey || key === 'y')
    return
  }
  if ((mod && key === 'k') || key === '/') {
    event.preventDefault()
    search()
    return
  }
  if (key === '?') {
    dialog.value = 'keys'
    return
  }
  if (key === 'f' && !mod) {
    mobileNav.value = false
    focusMode.value = !focusMode.value
    return
  }
  if (locked.value || !card.value || focusMode.value || mode.value !== '卡片') return
  if (mod && key === 'd') {
    event.preventDefault()
    if (doc.value.block.length < 64) duplicate(false)
    return
  }
  if (mod || !event.target.closest?.('.blockCard, .entry[draggable]')) return
  if (event.target.closest('.blockCard') && !event.target.closest('.blockCard').classList.contains('chosen'))
    return
  if (event.target.closest('.entry') && !event.target.closest('.entry').classList.contains('active')) return
  if (key === 'delete' || key === 'backspace') {
    event.preventDefault()
    if (!event.repeat && doc.value.block.length > 1) remove()
    return
  }
  const vector = { arrowleft: [-1, 0], arrowright: [1, 0], arrowup: [0, -1], arrowdown: [0, 1] }[key]
  if (!vector || wide.value) return
  event.preventDefault()
  const next = { ...position.value }
  next[event.shiftKey ? 'span_col' : 'col'] += vector[0]
  next[event.shiftKey ? 'span_row' : 'row'] += vector[1]
  if (
    next.col < 1 ||
    next.row < 1 ||
    next.row > 4096 ||
    next.span_col < 1 ||
    next.span_row < 1 ||
    next.span_row > 32
  )
    return
  update(next)
}
function revealSelection() {
  nextTick(() => {
    if (card.value) editor.value?.reveal(card.value.id)
  })
}
const titles = computed(() => doc.value.display.page_titles || [])
function writeTitles(next) {
  while (next.length && !next.at(-1)) next.pop()
  if (next.length) doc.value.display.page_titles = next
  else delete doc.value.display.page_titles
}
function renamePage(title, n = page.value) {
  const next = titles.value.slice()
  while (next.length < n) next.push('')
  next[n - 1] = title
  writeTitles(next)
}
function duplicate(wholePage) {
  const destination = wholePage ? count.value + 1 : page.value
  const originals = wholePage ? cards.value : [card.value]
  const copies = duplicateBlocks(doc.value.block, originals, destination, wholePage)
  if (!copies.length) return
  if (wholePage && titles.value[page.value - 1]) {
    const title = titles.value[page.value - 1]
    renamePage(title.length <= 37 ? title + ' 副本' : title, destination)
  }
  page.value = destination
  choose(
    copies[
      Math.max(
        0,
        originals.findIndex((b) => b.id === selected.value),
      )
    ],
  )
  revealSelection()
}
function swap(n) {
  const next = Array.from({ length: count.value }, (_, i) => titles.value[i] || '')
  const title = next[n - 1]
  next[n - 1] = next[page.value - 1]
  next[page.value - 1] = title
  writeTitles(next)
  swapPages(doc.value.block, page.value, n)
  page.value = n
}
function removePage() {
  if (!confirm('删除第 ' + page.value + ' 页和其中的 ' + cards.value.length + ' 张卡片？')) return
  const n = page.value
  writeTitles(titles.value.filter((_, i) => i !== n - 1))
  doc.value.block = doc.value.block.filter((b) => (b.page || 1) !== n)
  cleanEmptySources()
  for (const b of doc.value.block) if (b.page > n) b.page--
  go(Math.min(count.value, n))
}
function locate(b) {
  choose(b)
  editor.value?.reveal(b.id)
}
function choose(b) {
  selected.value = b.id
  tab('卡片')
}
function go(n) {
  mobileNav.value = false
  page.value = n
  selected.value = cards.value[0]?.id
  tab('卡片')
  revealSelection()
}
async function sendControl(verb) {
  if (dirty.value || locked.value || refreshing.value || !card.value) return
  refreshing.value = true
  refreshEpoch++
  error.value = ''
  try {
    const res = await request('?control=' + encodeURIComponent(card.value.id), verb)
    values.value = res.values
  } catch (e) {
    error.value = e.message
  } finally {
    refreshing.value = false
  }
}
function prepareControl(b) {
  const service = b.type === 'service'
  const list = doc.value.source
  const existing = list.find((s) => s.name === b.source)
  if (!(service ? existing?.url.startsWith('systemd://') : /^https?:/i.test(existing?.url))) {
    if (list.length >= 32) {
      error.value = '数据源数量已达上限'
      return false
    }
    let name = service ? 'service' : 'switch'
    while (list.some((s) => s.name === name)) name += '_'
    list.push({ name, url: service ? 'systemd://example.service' : '', interval: 5 })
    b.source = name
  }
  b.path = service ? 'state' : 'enabled'
  if (!service)
    Object.assign(b, {
      on_method: 'POST',
      off_method: 'POST',
      on_value: 'true',
      off_value: 'false',
      on_url: '',
      off_url: '',
    })
  b.unit = ''
  delete b.alert_above
  delete b.alert_below
  return true
}
function cleanEmptySources() {
  doc.value.source = doc.value.source.filter(
    (s) => s.url || !/^switch_*$/.test(s.name) || doc.value.block.some((b) => b.source === s.name),
  )
}
function journalSource() {
  const list = doc.value.source
  const found = list.find((s) => s.url === 'systemd://pulsar-collector.service')
  if (found) return found.name
  if (list.length >= 32) {
    error.value = '数据源数量已达上限'
    return ''
  }
  let name = 'collector'
  while (list.some((s) => s.name === name)) name += '_'
  list.push({ name, url: 'systemd://pulsar-collector.service', interval: 5 })
  return name
}
function acceptWidget(block) {
  if (['service', 'http_switch'].includes(block.type)) {
    block.source = ''
    if (!prepareControl(block)) return
  }
  if (block.type === 'journal') {
    block.source = journalSource()
    if (!block.source) return
  }
  if (doc.value.block.length >= 64) return
  mobileNav.value = false
  doc.value.block.push(block)
  choose(block)
  dialog.value = ''
  revealSelection()
}
function add(n) {
  mobileNav.value = false
  const src = doc.value.source[0]
  const b = {
    id: newId(doc.value.block),
    title: '新卡片',
    page: n,
    source: src.name,
    type: 'metric',
    path: src.url === 'builtin://system' ? 'cpu' : src.url.startsWith('systemd://') ? 'state' : 'value',
    span_col: Math.floor(columns.value / 2),
    span_row: 3,
  }
  doc.value.block.push(b)
  page.value = n
  choose(b)
  revealSelection()
}
function remove() {
  const a = doc.value.block
  a.splice(a.indexOf(card.value), 1)
  cleanEmptySources()
  if (titles.value.length > count.value) writeTitles(titles.value.slice(0, count.value))
  go(Math.min(page.value, count.value))
}
function move(from, to) {
  if (!from || !to || from === to) return
  const a = doc.value.block,
    index = a.indexOf(to)
  const prev = [from.row, from.col, to.row, to.col]
  unpin(from)
  unpin(to)
  if (prev[0]) Object.assign(to, { row: prev[0], col: prev[1] })
  if (prev[2]) Object.assign(from, { row: prev[2], col: prev[3] })
  for (const b of [from, to]) {
    if (
      b.row &&
      (b.col + b.span_col - 1 > columns.value || cards.value.some((x) => x !== b && x.row && overlaps(x, b)))
    ) {
      unpin(from)
      unpin(to)
      if (prev[0]) Object.assign(from, { row: prev[0], col: prev[1] })
      if (prev[2]) Object.assign(to, { row: prev[2], col: prev[3] })
      return invalid()
    }
  }
  a.splice(a.indexOf(from), 1)
  a.splice(index, 0, from)
  choose(from)
}
function changeSource() {
  cleanEmptySources()
  if (['service', 'http_switch'].includes(card.value.type)) return
  const b = card.value
  if (b.type === 'journal' && source.value.url.startsWith('systemd://')) return
  if (b.type === 'toggle' && local.value) return
  if (b.type === 'plugin:docker') return
  if (b.type?.startsWith('plugin:')) {
    b.path = local.value ? plugins.value[b.type]?.path || 'cpu' : 'value'
    b.unit = local.value ? plugins.value[b.type]?.unit || '' : ''
    return
  }
  if (b.type !== 'sparkline') b.type = 'metric'
  b.path = local.value ? 'cpu' : source.value.url.startsWith('systemd://') ? 'state' : 'value'
  if (b.type === 'metric') b.unit = ''
}
function changeType() {
  const b = card.value
  if (b.type !== 'plugin:chart') delete b.plot
  if (plugins.value[b.type]) {
    const p = plugins.value[b.type]
    if (local.value && (b.type === 'plugin:docker' || !b.path || ['docker','clock','terminal','settings','oled_shift'].includes(b.path))) {
      b.path = p.path
      b.unit = p.unit
    }
    return
  }
  if (b.path === 'docker') b.path = 'cpu'
  if (['service', 'http_switch'].includes(b.type)) {
    if (!prepareControl(b)) b.type = 'metric'
    cleanEmptySources()
    return
  }
  if (['toggle', 'journal'].includes(b.type)) {
    if (b.type === 'journal' && !source.value.url.startsWith('systemd://')) {
      const name = journalSource()
      if (!name) {
        b.type = 'metric'
        return
      }
      b.source = name
    }
    b.path = b.type === 'journal' ? 'journal' : 'oled_shift'
    b.unit = ''
    delete b.alert_below
    delete b.alert_above
    return
  }
  if (['network', 'history', 'icon', 'clock'].includes(b.type)) {
    b.path = { network: 'rx', history: 'cpu', icon: 'terminal', clock: 'clock' }[b.type]
    if (b.type === 'clock' && (!b.title || b.title === '新卡片')) b.title = '时钟'
    if (!b.row && b.type !== 'clock') Object.assign(b, size({ type: b.type }, columns.value, false))
    delete b.alert_below
    delete b.alert_above
    b.unit = b.type === 'network' ? 'KiB/s' : ''
  } else {
    if (
      local.value &&
      [
        'terminal',
        'settings',
        'clock',
        'auto_brightness',
        'oled_shift',
        ...preferences.value.toggles.map((t) => t.key),
      ].includes(b.path)
    )
      b.path = 'cpu'
    if (b.path === 'journal' && source.value.url.startsWith('systemd://')) b.path = 'state'
    if (b.type === 'ring') b.unit = '%'
  }
}
function threshold(key, field) {
  if (!field.value) delete card.value[key]
  else if (Number.isFinite(field.valueAsNumber)) card.value[key] = field.valueAsNumber
}
function cycle(field) {
  const n = Number(field.value)
  if (Number.isInteger(n) && (n === 0 || (n >= 5 && n <= 3600))) doc.value.display.cycle_seconds = n
  else field.value = doc.value.display.cycle_seconds || 0
}
function addSource(s, fields = []) {
  if (!fieldSource.value) doc.value.source.push(s)
  dialog.value = ''
  error.value = ''
  if (replacePath.value) {
    card.value.path = fields[0]
    return
  }
  if (!fields.length) return
  const added = []
  for (const path of fields) {
    const parts = path.split('.')
    const title = parts.slice(-2).some((part) => /^\d+$/.test(part))
      ? parts.slice(-3).join('.')
      : parts.at(-1)
    const block = {
      id: newId(doc.value.block),
      title,
      page: page.value,
      source: s.name,
      type: 'metric',
      path,
      span_col: Math.floor(columns.value / 2),
      span_row: 3,
    }
    doc.value.block.push(block)
    added.push(block)
  }
  choose(added[0])
  revealSelection()
}
function rename(s, name) {
  for (const b of doc.value.block) if (b.source === s.name) b.source = name
  s.name = name
}
function download() {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([text.value], { type: 'text/plain' }))
  a.download = 'board.toml'
  a.click()
  setTimeout(() => URL.revokeObjectURL(a.href), 1000)
}
</script>
<template>
  <header>
    <button
      class="mobile-nav"
      title="页面和卡片"
      aria-label="页面和卡片"
      :aria-expanded="mobileNav"
      @click="mobileNav = !mobileNav"
    >
      <X v-if="mobileNav" /><PanelLeft v-else />
    </button>
    <Orbit :size="24" /><strong class="text-base"
      >Pulsar <span class="font-normal text-neutral-400">Studio</span></strong
    >
    <span class="ml-auto flex items-center gap-2 text-neutral-400"
      ><i class="size-1.5 rounded-full" :class="online ? 'bg-emerald-400' : 'bg-neutral-500'" />{{
        online ? '已连接' : '未连接'
      }}</span
    >
    <div class="toolgroup">
      <button
        :title="past.length ? '撤销 · ' + current.label + ' (⌘ Z)' : '撤销 (Ctrl / ⌘ Z)'"
        aria-label="撤销"
        :disabled="historyLocked || !past.length"
        @click="step(false)"
      >
        <Undo2 />
      </button>
      <button
        :title="future.length ? '重做 · ' + future.at(-1).label + ' (⌘ ⇧ Z)' : '重做 (Ctrl / ⌘ Shift Z)'"
        aria-label="重做"
        :disabled="historyLocked || !future.length"
        @click="step(true)"
      >
        <Redo2 />
      </button>
      <button title="操作历史" aria-label="操作历史" :disabled="historyLocked" @click="dialog = 'history'">
        <History /><span class="history-count" v-if="past.length">{{ past.length }}</span>
      </button>
    </div>
    <button title="快捷键 (?)" aria-label="快捷键" class="key-help" @click="dialog = 'keys'">
      <Keyboard />
    </button>
    <button title="重新加载设备配置" aria-label="重新加载设备配置" :disabled="saving" @click="sync()">
      <RefreshCw />
    </button>
    <button title="看板配置" aria-label="看板配置" :disabled="!doc || saving" @click="dialog = 'config'">
      <CodeXml /><span class="hidden sm:inline">配置</span>
    </button>
    <button title="导出 TOML" aria-label="导出 TOML" :disabled="!doc" @click="download"><Download /></button>
    <button
      class="save"
      :class="{ pending: dirty }"
      title="保存到设备 (Ctrl / ⌘ S)"
      :disabled="!dirty || saving || conflict"
      @click="sync(true)"
    >
      {{ saving ? '同步中' : dirty ? '保存到设备' : '已同步' }}
    </button>
  </header>
  <div
    :class="{ conflict }"
    class="notice flex items-center gap-3 flex-wrap"
    role="alert"
    v-if="error || conflict"
  >
    <span>{{
      conflict ? error || '设备上有新版本。合并会保留双方未冲突的修改，确认保存后才写入。' : error
    }}</span>
    <template v-if="conflict">
      <button :disabled="saving" @click="mergeChanges">合并修改</button>
      <button @click="download">导出草稿</button>
      <button :disabled="saving" @click="sync()">读取设备版本</button>
    </template>
    <button v-else aria-label="关闭提示" class="ml-auto" @click="error = ''"><X /></button>
  </div>
  <div class="recovered row" role="status" v-else-if="restored && dirty">
    已恢复此标签页的未保存草稿
    <button @click="sync()">放弃草稿</button>
    <button aria-label="关闭恢复提示" class="ml-auto" @click="restored = false"><X /></button>
  </div>
  <main
    v-if="doc"
    :inert="saving"
    @input.capture="editing"
    :class="{ focusMode, mobileNav, hideLeft: hideLeft || focusMode, hideRight: hideRight || focusMode }"
  >
    <aside>
      <PageTools
        :count="count"
        :page="page"
        :titles="titles"
        @rename="renamePage"
        :size="cards.length"
        :total="doc.block.length"
        @go="go"
        @add="add(count + 1)"
        @duplicate="duplicate(true)"
        @swap="swap"
        @remove="removePage"
      />
      <div class="row mb-3">
        <b>卡片</b><small>{{ cards.length }}</small>
        <button class="ml-auto" :disabled="doc.block.length >= 64" @click="dialog = 'library'">组件库</button>
      </div>
      <div class="card-search">
        <Search :size="14" />
        <input ref="searchBox" v-model="query" aria-label="搜索全部卡片" placeholder="搜索全部卡片" />
        <button v-if="query" aria-label="清除搜索" @click="query = ''"><X /></button>
        <kbd v-else>/</kbd>
      </div>
      <small v-if="query && !matches.length">没有找到卡片</small>
      <button
        class="entry"
        :title="b.title"
        v-for="(b, i) in matches"
        :key="b.id"
        :class="{ active: b === card }"
        :draggable="!query"
        @dragstart="dragged = b"
        @dragend="dragged = null"
        @dragover.prevent
        @drop.prevent="move(dragged, b)"
        @click="selectMatch(b)"
      >
        <component :is="icons[b.type] || Hash" /><span class="truncate">{{ b.title }}</span>
        <small v-if="query" class="ml-auto">第 {{ b.page || 1 }} 页</small>
        <small
          v-else-if="editor?.preview[i]"
          class="ml-auto shrink-0"
          :class="{ 'text-sky-300': editor.shifted(i) }"
          >第 {{ editor.preview[i].row }} 行</small
        >
        <GripVertical class="opacity-50" />
      </button>
      <button class="entry mt-3" :disabled="doc.block.length >= 64" @click="add(page)">
        <Plus />添加卡片
      </button>
    </aside>
    <section class="canvas">
      <div class="row canvas-tools sticky top-0 z-10">
        <button
          class="pane-toggle"
          v-if="!focusMode"
          title="切换左栏"
          :aria-pressed="!hideLeft"
          @click="hideLeft = !hideLeft"
        >
          <PanelLeft />
        </button>
        <GridSettings
          v-if="!focusMode"
          :display="doc.display"
          :blocks="doc.block"
          :screen="screen"
          @open="dialog = 'grid'"
          @close="dialog = ''"
        />
        <button v-if="!focusMode && cards.some((b) => b.row)" @click="autoArrange()">本页自动排列</button>
        <div v-if="focusMode" class="row">
          <button :disabled="page === 1" @click="go(page - 1)" aria-label="上一页">‹</button>
          {{ page }} / {{ count }}
          <button :disabled="page === count" @click="go(page + 1)" aria-label="下一页">›</button>
        </div>
        <div class="ml-auto flex items-center gap-1">
          <small class="orientation-caption" v-if="!focusMode">{{ dirty ? '保存后旋转' : '设备方向' }}</small>
          <button
            v-if="!focusMode"
            title="竖屏"
            aria-label="竖屏"
            :class="{ active: !wide }"
            @click="orient(false)"
          >
            <Smartphone />
          </button>
          <button
            v-if="!focusMode"
            title="横屏"
            aria-label="横屏"
            :class="{ active: wide }"
            @click="orient(true)"
          >
            <RectangleHorizontal />
          </button>
          <button
            :title="focusMode ? '退出专注模式 (F)' : '专注模式 (F)'"
            :aria-label="focusMode ? '退出专注模式' : '专注模式'"
            @click="focusMode = !focusMode"
          >
            <Minimize2 v-if="focusMode" /><Maximize2 v-else />
          </button>
          <button
            class="pane-toggle"
            v-if="!focusMode"
            title="切换右栏"
            :aria-pressed="!hideRight"
            @click="hideRight = !hideRight"
          >
            <PanelRight />
          </button>
        </div>
      </div>
      <div class="workbench" ref="workspace">
        <div class="sheetPair" :class="{ paired: !wide && !focusMode && roomy, landscape: wide }">
          <GridEditor
            ref="editor"
            :readonly="focusMode"
            :device="device"
            :issues="issues"
            @go="go"
            :cards="cards"
            :selected="selected"
            :columns="columns"
            :grid-rows="doc.display.grid_rows || 0"
            :pages="count"
            :page="page"
            :screen="screen"
            :wide="wide"
            :values="previewValues"
            :theme="doc.display.theme"
            @choose="choose"
            @update="update"
            @invalid="invalid"
          />
          <div v-if="!wide && !focusMode && roomy" class="companion" :class="{ alternate: count === 1 }">
            <button v-if="count > 1" @click="go(sidePage)">编辑第 {{ sidePage }} 页 →</button>
            <small v-else>横屏预览</small>
            <GridEditor
              readonly
              :wide="count === 1"
              :device="device"
              :issues="issues"
              :cards="doc.block.filter((b) => (b.page || 1) === sidePage)"
              :columns="columns"
              :grid-rows="doc.display.grid_rows || 0"
              :pages="count"
              :page="sidePage"
              :screen="screen"
              :values="previewValues"
              :theme="doc.display.theme"
              @go="go"
            />
          </div>
        </div>
      </div>
    </section>
    <aside class="properties">
      <div class="row inspector-tabs">
        <button
          v-for="m in ['卡片', '数据源', '显示', '设置']"
          :key="m"
          :class="{ active: mode === m }"
          @click="tab(m)"
        >
          {{ m }}
        </button>
      </div>
      <template v-if="mode === '卡片' && card">
        <div class="row">
          <b>卡片属性</b>
          <button
            class="ml-auto"
            title="上移"
            :disabled="card === cards[0]"
            @click="move(card, cards[cards.indexOf(card) - 1])"
          >
            <ChevronUp />
          </button>
          <button
            title="下移"
            :disabled="card === cards.at(-1)"
            @click="move(card, cards[cards.indexOf(card) + 1])"
          >
            <ChevronDown />
          </button>
          <button
            title="复制卡片"
            aria-label="复制卡片"
            :disabled="doc.block.length >= 64"
            @click="duplicate(false)"
          >
            <Copy />
          </button>
          <button title="移除卡片" :disabled="doc.block.length === 1" @click="remove"><Trash2 /></button>
        </div>
        <label>标题<input v-model="card.title" /></label>
        <div class="pair">
          <label
            >类型<select v-model="card.type" @change="changeType">
              <option
                v-for="(title, key) in types"
                :key="key"
                :value="key"
                :disabled="
                  !local && !(key.startsWith('plugin:') && key !== 'plugin:docker') &&
                  !['metric', 'ring', 'sparkline', 'journal', 'service', 'http_switch'].includes(key)
                "
              >
                {{ title }}
              </option>
            </select></label
          >
          <label
            >所在页面<select :value="page" @change="changePage(Number($event.target.value))">
              <option v-for="n in Math.min(count + 1, 12)" :key="n" :value="n">
                {{ titles[n - 1] || '第 ' + n + ' 页' }}
              </option>
            </select></label
          >
        </div>
        <div class="row mt-4">
          <b>网格</b><small>{{ card.row ? '已固定' : '自动填空' }}</small>
          <button class="ml-auto" @click="togglePin()">
            {{ card.row ? '解除固定' : '固定位置' }}
          </button>
        </div>
        <div class="grid grid-cols-4 gap-2">
          <label v-for="(label, k) in { col: '列', row: '行', span_col: '宽', span_row: '高' }" :key="k"
            >{{ label
            }}<input
              class="gridNumber"
              type="number"
              min="1"
              :max="k === 'row' ? 4096 : k === 'span_row' ? 32 : columns"
              :value="dimensions[k] ?? editor?.target?.[k] ?? position[k]"
              @input="dimensions[k] = $event.target.value"
              @change="field($event, k)"
              @blur="field($event, k)"
              @keydown.enter="$event.target.blur()"
          /></label>
        </div>
        <small v-if="wide">编辑竖屏坐标，横屏根据阅读顺序重排。</small>
        <label
          >数据源<select v-model="card.source" @change="changeSource">
            <option
              v-for="s in doc.source"
              :key="s.name"
              :disabled="
                (['journal', 'service'].includes(card.type) && !s.url.startsWith('systemd://')) ||
                (card.type === 'http_switch' && s.name !== card.source && !/^https?:/i.test(s.url)) ||
                (['toggle','plugin:docker'].includes(card.type) && s.url !== 'builtin://system')
              "
            >
              {{ s.name }}
            </option>
          </select></label
        >
        <ControlEditor
          v-if="['http_switch', 'service'].includes(card.type)"
          :key="card.id"
          :source="source"
          :card="card"
          :row="previewValues[card.id]"
          :locked="locked || dirty || refreshing"
          :shared="doc.block.some((b) => b !== card && b.source === card.source)"
          @refresh="refreshCard"
          @send="sendControl"
        />
        <label v-if="card.type === 'plugin:chart'">图形样式
          <select :value="card.plot || 'area'" @change="card.plot = $event.target.value">
            <option value="area">面积图</option><option value="line">折线图</option><option value="bar">柱状图</option>
          </select>
        </label>
        <small v-if="card.type === 'plugin:docker'">每 10 秒读取本机容器。启停权限由设备上的采集服务单独授权。</small>
        <template v-if="card.type === 'journal'">
          <label
            >服务地址<input
              v-model.trim="source.url"
              :readonly="doc.block.some((b) => b !== card && b.source === card.source)"
              placeholder="systemd://docker.service"
          /></label>
          <small v-if="doc.block.some((b) => b !== card && b.source === card.source)"
            >共享数据源。要单独查看其他服务，请先添加 systemd 数据源。</small
          >
          <small v-else>只读，最新消息在前。仅设备端已授权的服务可用。</small>
          <p v-if="previewValues[card.id]?.error">
            {{ previewValues[card.id].error }}。请在设备端授权此服务。
          </p>
          <pre class="log-tail">{{
            previewValues[card.id]?.log?.split('\n').reverse().join('\n') ||
            (dirty ? '保存后获取日志' : '暂无日志')
          }}</pre>
          <button :disabled="dirty || refreshing" @click="refreshCard">刷新日志</button>
        </template>
        <template v-if="card.type === 'toggle'">
          <label
            >控制项<select v-model="card.path">
              <option value="oled_shift">OLED 像素位移</option>
              <option value="auto_brightness">自动亮度</option>
              <option v-for="t in preferences.toggles" :key="t.key" :value="t.key">
                {{ t.group }} · {{ t.label }}
              </option>
            </select></label
          >
          <label class="row"
            ><input
              type="checkbox"
              :checked="doc.display[card.path] ?? preferences.defaults[card.path] ?? false"
              @change="doc.display[card.path] = $event.target.checked"
            />开启</label
          >
          <small>手机点按立即切换，网页修改保存后生效。</small>
        </template>
        <label v-if="card.type === 'icon'"
          >打开<select v-model="card.path">
            <option value="terminal">终端</option>
            <option value="settings">设置</option>
          </select></label
        >
        <div
          v-if="
            !['plugin:docker', 'icon', 'history', 'network', 'clock', 'journal', 'toggle', 'service', 'http_switch'].includes(
              card.type,
            )
          "
          class="pair"
        >
          <label>字段路径<input v-model="card.path" list="fields" placeholder="data.0.value" /></label>
          <datalist id="fields">
            <option
              v-for="f in local
                ? [
                    'cpu',
                    'memory',
                    'disk',
                    'battery',
                    'rx',
                    'tx',
                    'load',
                    'batteryVoltage',
                    'batteryCurrent',
                    'batteryPower',
                    'pmicTemp',
                    'batteryTemp',
                    'ambientLux',
                    'brightness',
                    'cpuTemp',
                    'gpuTemp',
                  ]
                : source?.url.startsWith('systemd://')
                  ? ['state', 'active']
                  : []"
              :key="f"
            >
              {{ f }}
            </option>
          </datalist>
          <label>单位<input v-model="card.unit" /></label>
        </div>
        <button v-if="/^https?:/i.test(source?.url)" class="active mt-2" @click="openFields(source, true)">
          选择 JSON 字段
        </button>
        <template v-if="['plugin:chart', 'metric', 'ring', 'sparkline'].includes(card.type || 'metric')">
          <div class="pair">
            <label v-for="(label, key) in { alert_below: '告警下限', alert_above: '告警上限' }" :key="key"
              >{{ label }}
              <input
                type="number"
                step="any"
                placeholder="不限制"
                :value="card[key] ?? ''"
                @input="threshold(key, $event.target)"
              />
            </label>
          </div>
          <small class="text-amber-300" v-if="card.alert_below >= card.alert_above">下限须小于上限。</small>
        </template>
        <div class="pair">
          <label
            >样式<select :value="card.style || ''" @change="card.style = $event.target.value">
              <option value="">跟随全局</option>
              <option v-for="(v, k) in styles" :key="k" :value="k">{{ v }}</option>
            </select></label
          >
          <label
            >强调色<input
              type="color"
              :value="card.color || doc.display.accent || '#65e3bd'"
              @input="card.color = $event.target.value"
          /></label>
        </div>
        <button v-if="card.color" @click="delete card.color">跟随全局强调色</button>
        <Appearance :display="doc.display" :card="card" :fonts="fonts" />
        <label>自定义 CSS<textarea rows="2" v-model="card.css" placeholder="border-radius: 12px;" /></label>
        <small>支持 color、background-color、border-color（#RRGGBB）和 border-radius（px）。</small>
        <DeviceTrend
          v-if="!['plugin:docker', 'icon', 'clock', 'journal', 'toggle', 'service', 'http_switch'].includes(card.type)"
          :card="card"
          :row="previewValues[card.id]"
          :timeline="savedSeries.get(card.id) === seriesKey(card) ? timeline : null"
          :locked="locked || dirty"
          :pending="refreshing"
          v-model:seconds="seconds"
          @refresh="refreshCard"
        />
      </template>
      <template v-else-if="mode === '数据源'">
        <div v-for="(s, i) in doc.source" :key="i" class="mb-6 pb-6 border-b border-neutral-800">
          <div class="row">
            <b>{{
              s.url === 'builtin://system'
                ? '本机资源'
                : s.url.startsWith('systemd://')
                  ? '系统服务'
                  : 'JSON API'
            }}</b>
            <button
              class="ml-auto"
              title="删除未使用的数据源"
              :disabled="doc.block.some((b) => b.source === s.name)"
              @click="deleteSource(i)"
            >
              <Trash2 />
            </button>
          </div>
          <div class="pair">
            <label>名称<input :value="s.name" @change="rename(s, $event.target.value)" /></label
            ><label>间隔（秒）<input type="number" min="1" max="86400" v-model.number="s.interval" /></label>
          </div>
          <label>地址<input v-model.trim="s.url" @input="error = ''" placeholder="https://" /></label>
          <div v-if="/^https?:/i.test(s.url)" class="row mt-2">
            <small>{{ doc.block.filter((b) => b.source === s.name).length }} 张卡片共用</small>
            <button
              class="ml-auto active"
              :disabled="!!sourceProblem(s, doc.source) || doc.block.length >= 64"
              @click="openFields(s)"
            >
              从字段创建卡片
            </button>
          </div>
          <small class="text-amber-300" v-if="sourceProblem(s, doc.source)">{{
            sourceProblem(s, doc.source)
          }}</small>
        </div>
        <button class="active" :disabled="doc.source.length >= 32" @click="openFields()">
          <Plus />添加数据源
        </button>
        <p>
          支持 HTTP(S) JSON、builtin://system 和
          systemd://docker.service。添加后在卡片中选择数据源和字段路径。
        </p>
      </template>
      <template v-else-if="mode === '设置' && preferences">
        <b>终端、软键盘与顶栏</b>
        <p>保存到设备后，设置会应用到所有终端标签。</p>
        <section v-for="group in ['终端', '软键盘', '顶栏']" :key="group" class="mt-5">
          <b>{{ group }}</b>
          <label
            v-for="item in preferences.toggles.filter((t) => t.group === group)"
            :key="item.key"
            class="flex items-center gap-2"
          >
            <input
              type="checkbox"
              :checked="doc.display[item.key] ?? preferences.defaults[item.key]"
              @change="doc.display[item.key] = $event.target.checked"
            />
            {{ item.label }}
          </label>
          <template v-if="group === '终端'">
            <div class="pair">
              <label
                >终端字号<select
                  :value="doc.display.terminal_font_size ?? preferences.defaults.terminal_font_size"
                  @change="doc.display.terminal_font_size = +$event.target.value"
                >
                  <option v-for="n in 11" :key="n" :value="n + 11">{{ n + 11 }} px</option>
                </select></label
              >
              <label
                >终端配色<select
                  :value="doc.display.terminal_scheme ?? preferences.defaults.terminal_scheme"
                  @change="doc.display.terminal_scheme = $event.target.value"
                >
                  <option v-for="name in preferences.schemes" :key="name">{{ name }}</option>
                </select></label
              >
            </div>
            <div
              class="mt-3 p-3 rounded-lg font-mono"
              :style="{
                backgroundColor:
                  preferences.colors[
                    doc.display.terminal_scheme ?? preferences.defaults.terminal_scheme
                  ]?.[17],
                color:
                  preferences.colors[
                    doc.display.terminal_scheme ?? preferences.defaults.terminal_scheme
                  ]?.[16],
                fontSize: (doc.display.terminal_font_size ?? preferences.defaults.terminal_font_size) + 'px',
              }"
            >
              ~$ echo Hello
            </div>
          </template>
        </section>
      </template>
      <template v-else-if="mode === '显示'">
        <b>设备显示</b>
        <label
          >自动轮播（秒）<input
            type="number"
            min="0"
            max="3600"
            :value="doc.display.cycle_seconds ?? 0"
            @change="cycle($event.target)"
        /></label>
        <small>0 关闭，多页看板可设置 5–3600 秒。</small>
        <label
          >全局样式<select
            :value="doc.display.theme || 'solid'"
            @change="doc.display.theme = $event.target.value"
          >
            <option v-for="(v, k) in styles" :key="k" :value="k">{{ v }}</option>
          </select></label
        >
        <Appearance :display="doc.display" :fonts="fonts" :upload="upload" />
        <b>动态背景</b>
        <small v-if="frames.swaps != null">
          {{ video.gpu ? 'GPU 合成' : '未确认 GPU 合成' }} · 近 3 秒交换 {{ frames.swaps }} 帧
          <template v-if="frames.median != null"
            ><br />间隔中位数 {{ frames.median.toFixed(1) }} ms · P95 {{ frames.p95.toFixed(1) }} ms</template
          >
          <br />包含静止等待时间，仅统计 Qt 提交。
        </small>
        <label
          >GPU 效果
          <select :value="doc.display.ambient ?? 'off'" @change="doc.display.ambient = $event.target.value">
            <option value="off">关闭</option>
            <option value="aurora">极光</option>
            <option value="dusk">暮色</option>
            <option value="tide">潮汐</option>
          </select>
        </label>
        <template v-if="doc.display.ambient && doc.display.ambient !== 'off'">
          <label
            >目标帧率 {{ doc.display.ambient_fps ?? 10 }} fps
            <input
              type="range"
              min="1"
              max="30"
              :value="doc.display.ambient_fps ?? 10"
              @input="doc.display.ambient_fps = +$event.target.value"
            />
          </label>
          <small>{{
            video.gpu ? '微光动画优先于视频，操作和待机时暂停。' : '未检测到 GPU 合成，将保留静态背景。'
          }}</small>
        </template>
        <b>视频壁纸</b>
        <small>{{ video.status || '未检测到硬解能力' }}</small>
        <label v-if="video.supported || doc.display.video_wallpaper"
          >设备上的 H.264 MP4 路径
          <input v-model="doc.display.video_wallpaper" placeholder="/home/user/videos/sky.mp4" />
        </label>
        <small v-if="video.supported">静音循环，硬解失败时保留图片。留空停用。</small>
        <DeviceHealth :display="doc.display" :values="values" />
        <b>OLED 保护</b>
        <button
          @click="
            Object.assign(doc.display, {
              oled_shift: true,
              shift_interval: 60,
              idle_dim_seconds: 120,
              dim_percent: 65,
              idle_black_seconds: 0,
            })
          "
        >
          常亮推荐 · 每分钟微移，2 分钟变暗
        </button>
        <label class="flex gap-2"
          ><input type="checkbox" v-model="doc.display.oled_shift" />定时微移画面</label
        >
        <label v-if="doc.display.oled_shift"
          >微移间隔（秒）<input
            type="number"
            min="10"
            max="3600"
            :value="doc.display.shift_interval ?? 60"
            @input="doc.display.shift_interval = +$event.target.value"
        /></label>
        <label
          >空闲变暗（秒，0 关闭）<input
            type="number"
            min="0"
            max="86400"
            :value="doc.display.idle_dim_seconds ?? 0"
            @input="doc.display.idle_dim_seconds = +$event.target.value"
        /></label>
        <label v-if="doc.display.idle_dim_seconds"
          >降低亮度 {{ doc.display.dim_percent ?? 65 }}%<input
            type="range"
            min="10"
            max="90"
            :value="doc.display.dim_percent ?? 65"
            @input="doc.display.dim_percent = +$event.target.value"
        /></label>
        <label
          >纯黑待机（秒，0 关闭）
          <input
            type="number"
            min="0"
            max="86400"
            :value="doc.display.idle_black_seconds ?? 0"
            @input="doc.display.idle_black_seconds = +$event.target.value"
          />
        </label>
        <small>至少 10 秒，须晚于变暗。首次轻触只唤醒。</small>
        <label
          >顺时针旋转<select v-model="doc.display.rotation">
            <option v-for="n in [0, 90, 180, 270]" :key="n" :value="n">{{ n }}°</option>
          </select></label
        >
        <label
          >居中挖孔安全区 · {{ doc.display.cutout_inset ?? 0 }} px
          <input
            type="range"
            min="0"
            max="96"
            step="1"
            :value="doc.display.cutout_inset ?? 0"
            @input="doc.display.cutout_inset = +$event.target.value"
          />
        </label>
        <small>竖屏将顶栏分到两侧，横屏自动留出摄像头所在的一边。0 关闭，数值按缩放前的逻辑像素计算。</small>
        <label
          >缩放<input type="number" min=".5" max="4" step=".05" v-model.number="doc.display.scale"
        /></label>
        <label class="flex gap-2"><input type="checkbox" v-model="doc.display.fullscreen" />全屏</label>
        <p>动态效果与设备共用着色器。按 F 隐藏编辑工具，左右方向键切页。图片和视频壁纸以设备为准。</p>
      </template>
      <p v-else>添加卡片来配置本页。</p>
    </aside>
  </main>
  <button v-if="mobileNav" class="nav-scrim" aria-label="收起页面和卡片" @click="mobileNav = false"></button>
  <HistoryDialog
    v-if="dialog === 'history'"
    :rows="historyRows"
    :index="past.length"
    :saved="original"
    :cached="cached"
    @jump="jumpTo"
    @clear="clearSteps"
    @close="dialog = ''"
  />
  <dialog
    v-if="dialog === 'keys'"
    class="studio-dialog keys"
    aria-label="快捷键"
    :ref="
      (el) => {
        if (el && !el.open) el.showModal()
      }
    "
    @cancel.prevent="dialog = ''"
  >
    <div class="row">
      <h2>快捷键</h2>
      <button class="ml-auto" aria-label="关闭快捷键" @click="dialog = ''"><X /></button>
    </div>
    <div
      class="row"
      v-for="(shortcut, name) in {
        保存到设备: '⌘ S',
        撤销: '⌘ Z',
        重做: '⌘ Shift Z',
        复制卡片: '⌘ D',
        搜索全部卡片: '/',
        专注模式: 'F',
        移动选中的卡片: '← ↑ ↓ →',
        调整宽高: 'Shift + 方向键',
        移除选中的卡片: 'Delete',
        取消拖动: 'Esc',
      }"
      :key="name"
    >
      {{ name }}<kbd class="ml-auto">{{ shortcut }}</kbd>
    </div>
    <p>Windows / Linux 使用 Ctrl 替代 ⌘。方向键适用于竖屏画布。输入框保留原生文字撤销。</p>
  </dialog>
  <WidgetLibrary
    :plugins="plugins"
    v-if="dialog === 'library'"
    :blocks="doc.block"
    :sources="doc.source"
    :columns="columns"
    :page="page"
    @add="acceptWidget"
    @close="dialog = ''"
  />
  <ConfigDialog v-if="dialog === 'config'" :initial="text" :apply="applyRaw" @close="dialog = ''" />
  <SourceDialog
    v-if="dialog === 'source'"
    :sources="doc.source"
    :existing="fieldSource"
    :saved="!!fieldSourceSaved"
    :read-fields="readFields"
    :page="page"
    :single="replacePath"
    :available="64 - doc.block.length"
    @add="addSource"
    @close="dialog = ''"
  />
</template>

<style scoped>
@media (max-width: 480px) {
  header > strong,
  header > svg {
    display: none;
  }
  header > button {
    padding-inline: 6px;
  }
}
</style>
