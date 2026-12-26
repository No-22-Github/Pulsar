<script setup>
import { computed, ref, inject, unref, onMounted, onUnmounted, watch } from 'vue'
import { declarations, palettes } from './appearance.mjs'
import { place, overlaps, visibleRows, rowPitch, gridGap, viewport, cutoutArea } from './grid.mjs'
import { status } from './health.mjs'
import AmbientPaper from './AmbientPaper.vue'
import DeviceBar from './DeviceBar.vue'
import Preview from './Preview.vue'
const props = defineProps({
  device: Object,
  issues: Number,
  readonly: Boolean,
  cards: Array,
  columns: Number,
  gridRows: Number,
  screen: Object,
  pages: Number,
  page: Number,
  selected: String,
  wide: Boolean,
  values: Object,
  theme: String,
})
const display = inject('pulsarDisplay', {})
const palette = computed(() => ({ ...palettes.经典, ...unref(display) }))
const corners = computed(() =>
  props.cards.map((card) => declarations(card.css)['border-radius'] ?? (palette.value.radius ?? 12) + 'px'),
)
const emit = defineEmits(['go', 'choose', 'update', 'invalid'])
const stage = ref(null),
  gesture = ref(null),
  ghost = ref(null)
const cols = computed(() => props.columns * (props.wide ? 2 : 1))
const warnings = computed(() => props.cards.map((card) => status(card, props.values[card.id])))
const cells = computed(() => place(props.cards, props.columns, props.wide))
const used = computed(() => Math.max(1, ...cells.value.map((c) => c.row + c.span_row - 1)))
const capacity = computed(() => {
  const limit = visibleRows(props.wide, props.gridRows || 0)
  return props.wide && limit ? Math.max(limit, used.value) : limit
})
const board = ref(null),
  pane = ref(null),
  available = ref(0)
const observer = new ResizeObserver(([entry]) => (available.value = entry.contentRect.width))
onMounted(() => {
  available.value = board.value.getBoundingClientRect().width
  observer.observe(board.value)
})
onUnmounted(() => observer.disconnect())
watch(
  () => [props.page, props.wide],
  () => {
    pane.value.scrollTop = 0
  },
)
const view = computed(() =>
  viewport(props.screen?.width || 424, props.screen?.height || 916, props.wide, unref(display)?.scale),
)
const zoom = computed(() => available.value / view.value.width)
const safe = computed(() => {
  const c = palette.value
  const angle = ((c.rotation || 0) >= 180 ? 180 : 0) + (props.wide ? 90 : 0)
  const w = props.screen?.width || 424,
    h = props.screen?.height || 916
  const scale = (props.wide ? Math.max(w, h) : Math.min(w, h)) / view.value.width
  return cutoutArea(
    view.value.width,
    angle,
    c.cutout_inset || 0,
    scale,
    c.oled_shift ? c.shift_pixels || 1 : 0,
  )
})
const layout = computed(() => {
  const width = Math.max(1, view.value.width - 24 - safe.value.left - safe.value.right)
  const height = Math.max(
    1,
    view.value.height - 82 - safe.value.top - safe.value.bottom - (props.pages > 1 ? 21 : 0),
  )
  const gap = gridGap(width, height, cols.value, props.wide, props.gridRows, used.value)
  const pitch = rowPitch(width, height, cols.value, used.value, props.wide, props.gridRows, gap)
  return { width, height, gap, pitch, step: (width + gap) / cols.value }
})
const rows = computed(
  () =>
    Math.max(
      capacity.value || 1,
      ...cells.value.map((c) => c.row + c.span_row - 1),
      ...preview.value.map((c) => c.row + c.span_row - 1),
      ghost.value ? ghost.value.row + ghost.value.span_row - 1 : 0,
    ) + (gesture.value ? 3 : 0),
)
const blocked = computed(
  () => ghost.value && props.cards.some((b) => b.id !== ghost.value.id && b.row && overlaps(b, ghost.value)),
)
// Resolve the whole page with the proposed rectangle. Keep the original
// pointer anchor and the saved configuration untouched until release.
const preview = computed(() => {
  const target = ghost.value
  if (!target || blocked.value) return cells.value
  return place(
    props.cards.map((b) => (b.id === target.id ? target : b)),
    props.columns,
  )
})
function shifted(i) {
  const from = cells.value[i],
    to = preview.value[i]
  return to.id !== ghost.value?.id && (from.row !== to.row || from.col !== to.col)
}
function reveal(id) {
  const index = props.cards.findIndex((b) => b.id === id)
  stage.value?.querySelectorAll('.blockCard')[index]?.scrollIntoView({ block: 'center', inline: 'nearest' })
}
const target = computed(() => (blocked.value ? null : ghost.value))
function cancel() {
  gesture.value = ghost.value = null
}
defineExpose({ reveal, preview, shifted, target, cancel })
function style(c) {
  return { gridColumn: c.col + ' / span ' + c.span_col, gridRow: c.row + ' / span ' + c.span_row }
}
function begin(e, b, i) {
  if (props.readonly || e.button !== 0 || gesture.value) return
  emit('choose', b)
  if (props.wide) return
  e.currentTarget.setPointerCapture(e.pointerId)
  gesture.value = {
    pointer: e.pointerId,
    x: e.clientX,
    y: e.clientY,
    top: stage.value.getBoundingClientRect().top,
    cell: cells.value[i],
    resize: !!e.target.closest('.handle'),
  }
}
function drag(e) {
  const g = gesture.value
  if (!g || e.pointerId !== g.pointer) return
  const outer = stage.value.closest('.canvas')
  for (const canvas of [outer, pane.value]) {
    const bounds = canvas.getBoundingClientRect()
    if (e.clientY > bounds.bottom - 18) canvas.scrollTop += 12
    else if (e.clientY < bounds.top + 18) canvas.scrollTop -= 12
  }
  const bounds = stage.value.getBoundingClientRect()
  const dx = Math.round((e.clientX - g.x) / (layout.value.step * zoom.value))
  const dy = Math.round((e.clientY - g.y + g.top - bounds.top) / (layout.value.pitch * zoom.value))
  const c = { ...g.cell }
  if (g.resize) {
    c.span_col = Math.max(1, Math.min(cols.value - c.col + 1, c.span_col + dx))
    c.span_row = Math.max(1, Math.min(32, c.span_row + dy))
  } else {
    c.col = Math.max(1, Math.min(cols.value - c.span_col + 1, c.col + dx))
    c.row = Math.max(1, Math.min(4096, c.row + dy))
  }
  ghost.value = dx || dy ? c : null
}
function end(e) {
  if (gesture.value?.pointer !== e.pointerId) return
  if (ghost.value && e.type === 'pointerup') {
    if (blocked.value) emit('invalid')
    else emit('update', ghost.value)
  }
  gesture.value = ghost.value = null
}
</script>
<template>
  <div
    class="board"
    ref="board"
    :class="{ wide }"
    :style="{ '--ratio': view.width / view.height, aspectRatio: view.width + '/' + view.height }"
  >
    <div
      class="device"
      :data-ambient="palette.ambient || 'off'"
      :style="{
        backgroundColor: palette.background,
        color: palette.foreground,
        width: view.width + 'px',
        height: view.height + 'px',
        transform: 'scale(' + zoom + ')',
      }"
    >
      <AmbientPaper
        v-if="palette.ambient && palette.ambient !== 'off'"
        :mode="palette.ambient"
        :fps="palette.ambient_fps"
        :aspect="view.width / view.height"
        :device="device"
      />
      <div
        class="safeFrame"
        :style="{
          position: 'absolute',
          left: safe.left + 'px',
          top: safe.top + 'px',
          right: safe.right + 'px',
          bottom: safe.bottom + 'px',
        }"
      >
        <DeviceBar
          :center-gap="safe.center"
          :palette="palette"
          :device="device"
          :width="layout.width + 24"
          :page="page"
          :pages="pages"
          :issues="issues"
        />
        <div ref="pane" class="pane" :style="{ height: layout.height + 8 + 'px' }">
          <div
            ref="stage"
            class="stage"
            :class="{ guides: ghost }"
            :style="{
              '--cols': cols,
              '--rows': rows,
              width: layout.width + layout.gap + 'px',
              '--pitch': layout.step + 'px',
              '--rowPitch': layout.pitch + 'px',
              '--inset': '0 ' + layout.gap + 'px ' + layout.gap + 'px 0',
              marginBottom: -layout.gap + 'px',
            }"
          >
            <div v-if="capacity && gesture" class="fold" :style="{ gridRow: capacity }"></div>
            <button
              v-for="(b, i) in cards"
              :key="b.id"
              :aria-pressed="selected === b.id"
              :inert="readonly"
              class="blockCard"
              :title="warnings[i] || undefined"
              :class="{ chosen: selected === b.id, shifted: shifted(i), warning: !!warnings[i] }"
              :style="[
                style(preview[i]),
                {
                  backgroundColor:
                    ['liquid', 'frost'].includes(b.style || theme) &&
                    palette.ambient &&
                    palette.ambient !== 'off'
                      ? 'transparent'
                      : palette.background,
                  borderRadius: corners[i],
                },
              ]"
              @pointerdown="begin($event, b, i)"
              @pointermove="drag"
              @pointerup="end"
              @pointercancel="end"
              @lostpointercapture="end"
              @keydown.enter="emit('choose', b)"
            >
              <Preview :card="b" :values="values" :theme="theme" />
              <span v-if="!wide && selected === b.id" class="handle" title="拖动调整宽高"></span>
            </button>
            <div
              v-if="ghost"
              class="ghost"
              :class="{ blocked }"
              :style="[style(ghost), { borderRadius: (palette.radius ?? 12) + 'px' }]"
            >
              <span>{{ blocked ? '位置重叠' : ghost.span_col + ' × ' + ghost.span_row }}</span>
            </div>
          </div>
        </div>
        <div v-if="pages > 1" class="pageDots">
          <button
            v-for="n in pages"
            :key="n"
            :aria-label="'预览第 ' + n + ' 页'"
            :aria-current="page === n"
            @click="emit('go', n)"
          ></button>
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.board {
  position: relative;
  overflow: hidden;
  padding: 0;
  min-width: 0;
}
.device {
  position: absolute;
  inset: 0;
  transform-origin: top left;
  overflow: hidden;
}
.pane {
  position: absolute;
  left: 8px;
  right: 8px;
  top: 66px;
  padding: 4px;
  overflow-x: hidden;
  overflow-y: auto;
  scrollbar-width: none;
}
.pageDots {
  position: absolute;
  bottom: 5px;
  left: 50%;
  transform: translateX(-50%);
  display: flex;
}
.pageDots button {
  display: grid;
  place-items: center;
  width: 17px;
  height: 21px;
  padding: 0;
  min-height: 0;
  border: none;
  background: none;
}
.pageDots button:before {
  content: '';
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #555;
}
.pageDots button[aria-current='true']:before,
.pageDots button:hover:before {
  background: white;
}
</style>
<style scoped>
.warning::after {
  content: '';
  position: absolute;
  inset: 0;
  pointer-events: none;
  border: 2px solid #fbbf24;
  border-radius: inherit;
}

.fold {
  pointer-events: none;
  grid-column: 1 / -1;
  border-bottom: 1px dashed #ffffff40;
}
</style>
