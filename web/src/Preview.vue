<script setup>
import { serviceLabel, duration } from './health.mjs'
import { gauge, metricLayout } from './adaptive.mjs'
import { useBox } from './useBox.js'
import PluginPreview from './PluginPreview.vue'
import ClockPreview from './ClockPreview.vue'
import SparkPreview from './SparkPreview.vue'
import HistoryPreview from './HistoryPreview.vue'
import NetworkPreview from './NetworkPreview.vue'
import { computed, inject, unref } from 'vue'
import { declarations, palettes } from './appearance.mjs'
import { Terminal, Settings } from 'lucide-vue-next'
const props = defineProps({ card: Object, values: Object, theme: String })
const row = computed(() => props.values[props.card.id] || {})
const info = computed(() => props.values['@' + props.card.source] || {})
const type = computed(() => props.card.type || (props.card.unit === '%' ? 'ring' : 'metric'))
const display = inject('pulsarDisplay', {})
const colors = computed(() => ({ ...palettes.经典, ...unref(display) }))
const scale = computed(() => props.card.font_scale || colors.value.font_scale || 1)
const { el, plan } = useBox((w, h) => {
  if (type.value === 'ring') return gauge(w, h, scale.value)
  if (type.value === 'icon')
    return { side: w > h * 1.65 && w >= 96, label: h >= 60 || (w > h * 1.65 && w >= 96) }
  return metricLayout(w, h, scale.value)
})
const accent = computed(() => props.card.color || colors.value.accent)
const style = computed(() => {
  const palette = colors.value
  const css = declarations(props.card.css)
  const family = props.card.font_family || palette.font_family
  const base = css['background-color'] || palette.surface
  const mode = props.card.style || props.theme || 'solid'
  const result = {
    color: css.color || palette.foreground,
    '--service-ink': css.color || palette.foreground,
    '--muted': css.color ? css.color + 'b8' : palette.muted,
    '--accent': accent.value,
    '--scale': scale.value,
    borderRadius: css['border-radius'] ?? (palette.radius ?? 12) + 'px',
  }
  if (['ring', 'metric', 'icon'].includes(type.value)) {
    result.flexDirection = plan.value.side ? 'row' : 'column'
    result.gap = (plan.value.gap ?? plan.value.pad ?? 6) + 'px'
  }
  if (type.value === 'metric') {
    result.padding = 'min(18px, 7.5cqw, 10cqh)'
    if (plan.value.side) result.justifyContent = 'space-between'
  }
  if (family) result.fontFamily = JSON.stringify(family) + ', sans-serif'
  if (css['border-color']) result.border = '1px solid ' + css['border-color']
  if (mode === 'solid') result.background = base
  if (mode === 'gradient')
    result.background =
      'linear-gradient(90deg, color-mix(in srgb, var(--accent) 14%, ' + base + '), ' + base + ')'
  return result
})
const percent = computed(() => Math.min(100, Math.max(0, Number(row.value.text) || 0)))
const ringColor = computed(() => {
  const n = percent.value
  switch (props.card.path) {
    case 'cpu':
      return n < 40 ? '#4caf50' : n < 70 ? '#ffc107' : '#ff5252'
    case 'memory':
      return n < 50 ? '#2196f3' : n < 80 ? '#9c27b0' : '#e91e63'
    case 'disk':
      return n < 60 ? '#00e5ff' : n < 85 ? '#ff9800' : '#ff5252'
    case 'battery':
      return (info.value.info?.batteryOnline ?? info.value.info?.batteryNote === 'Charging')
        ? '#00e676'
        : n >= 80
          ? '#4caf50'
          : n >= 30
            ? '#ffc107'
            : '#ff5252'
    default:
      return accent.value
  }
})
</script>
<template>
  <div ref="el" class="tile" :class="[card.style || theme || 'solid', type]" :style="style">
    <PluginPreview v-if="['plugin:docker','plugin:chart'].includes(type)" :card="card" :row="row" />
    <div class="serviceInfo" v-else-if="type === 'service'">
      <span class="truncate"
        ><i
          :style="{
            background: row.error || row.text === 'failed' ? '#ff917e' : row.on ? accent : 'var(--muted)',
          }"
        />{{ card.title }}</span
      >
      <b class="truncate">{{ row.pending ? '执行中…' : serviceLabel(row) }}</b>
      <span v-if="plan && el?.clientHeight >= 100" class="truncate">{{
        row.actionError ||
        (row.on && row.service
          ? 'PID ' + (row.service.pid || '—') + '   ·   ' + duration(row.service.uptime)
          : row.text || 'systemd')
      }}</span>
    </div>
    <template v-else-if="type === 'http_switch'">
      <span class="truncate max-w-[86%]" :style="{ fontSize: 'min(24cqh, ' + 16 * scale + 'px)' }">{{
        card.title
      }}</span>
      <span
        v-if="type === 'http_switch' && !row.pending && !row.actionError && !row.error && row.on != null"
        class="switchTrack"
        :class="{ on: row.on }"
      ></span>
      <span
        v-else
        class="truncate max-w-[86%]"
        :style="{
          color: row.actionError || row.error ? '#ffb362' : row.on ? 'var(--accent)' : 'var(--muted)',
        }"
        >{{ row.pending ? '执行中…' : row.actionError || row.error || row.text || '等待状态' }}</span
      >
    </template>
    <template v-else-if="type === 'toggle'">
      <span class="truncate max-w-[86%]" :style="{ fontSize: 'min(24cqh, ' + 16 * scale + 'px)' }">{{
        card.title
      }}</span>
      <span
        class="switchTrack"
        :class="{
          on:
            colors[card.path] ??
            (card.path.startsWith('show_') || ['key_previews', 'terminal_portrait'].includes(card.path)),
        }"
      ></span>
    </template>
    <div v-else-if="type === 'journal'" class="journalText">
      <strong class="block truncate">{{ card.title }}{{ row.state ? '   ·   ' + row.state : '' }}</strong>
      <pre>{{ row.error || row.log?.split('\n').reverse().join('\n') || '暂无日志' }}</pre>
    </div>
    <ClockPreview v-else-if="type === 'clock'" />
    <SparkPreview v-else-if="type === 'sparkline'" :card="card" :row="row" />
    <template v-else-if="type === 'ring'">
      <span
        class="relative grid place-items-center shrink-0"
        :style="{ width: plan.diameter + 'px', height: plan.diameter + 'px' }"
      >
        <svg class="absolute inset-0 -rotate-90" viewBox="0 0 100 100" fill="none" stroke-width="8">
          <circle cx="50" cy="50" r="46" stroke="currentColor" stroke-opacity=".095" />
          <circle
            cx="50"
            cy="50"
            r="46"
            :stroke="ringColor"
            pathLength="100"
            :stroke-dasharray="percent + ' 100'"
            stroke-linecap="round"
          />
        </svg>
        <span class="text-center leading-tight min-w-0 w-[74%]">
          <strong class="block" :style="{ fontSize: plan.diameter * Math.min(0.24, 0.2 * scale) + 'px' }">{{
            row.text == null ? '—' : Math.round(percent) + '%'
          }}</strong>
          <span
            v-if="plan.inside && plan.diameter >= 52"
            class="block truncate text-neutral-400"
            :style="{ fontSize: plan.diameter * Math.min(0.125, 0.1 * scale) + 'px' }"
            >{{ card.title }}</span
          >
        </span>
      </span>
      <span
        v-if="!plan.inside || plan.extra"
        class="min-w-0 max-w-[90%] flex flex-col justify-center"
        :style="{
          height: plan.inside && plan.note ? plan.note + 'px' : undefined,
          gap: plan.gap + 'px',
          textAlign: plan.side ? 'left' : 'center',
        }"
      >
        <span
          v-if="!plan.inside"
          class="truncate leading-tight"
          :style="{ fontSize: Math.min(18 * scale, (plan.caption || 24) * 0.77) + 'px' }"
          >{{ card.title }}</span
        >
        <template v-if="plan.extra">
          <span v-if="card.path === 'cpu' && info.info?.cores?.length" class="flex gap-[3px] overflow-hidden">
            <span
              v-for="(v, i) in info.info.cores.slice(0, 12)"
              :key="i"
              class="size-[7px] rounded-[2px]"
              :style="{ background: v < 0.4 ? '#4caf50' : v < 0.7 ? '#ffc107' : '#ff5252' }"
            />
          </span>
          <span
            v-else
            class="truncate text-neutral-400 leading-tight"
            :style="{ fontSize: 12 * scale + 'px' }"
            >{{
              (!row.stale && row.error) ||
              (card.path === 'battery' && info.info?.batteryOnline
                ? 'Plugged in'
                : info.info?.[card.path + 'Note']) ||
              card.source
            }}</span
          >
        </template>
      </span>
    </template>
    <NetworkPreview v-else-if="type === 'network'" :title="card.title" :samples="info" :scale="scale" />
    <HistoryPreview v-else-if="type === 'history'" :title="card.title" :samples="info" :scale="scale" />
    <template v-else-if="type === 'icon'">
      <component
        :is="card.path === 'terminal' ? Terminal : Settings"
        :size="32"
        :style="{ width: plan.side ? 'min(26cqw,68cqh,80px)' : 'min(64cqw,48cqh,80px)', height: 'auto' }"
      />
      <span v-if="plan.label" class="truncate max-w-[86%]">{{ card.title }}</span>
    </template>
    <template v-else>
      <small class="leading-tight" :style="{ fontSize: plan.titleSize + 'px' }">{{ card.title }}</small>
      <b class="truncate max-w-full leading-tight" :style="{ fontSize: plan.valueSize + 'px' }"
        >{{ (!row.stale && row.error) || (row.text ?? '—') }} {{ card.unit }}</b
      >
    </template>
    <span
      v-if="row.stale && !['icon', 'clock'].includes(type)"
      class="stale"
      :title="row.time ? '上次更新 ' + new Date(row.time * 1000).toLocaleString() : '数据已过期'"
      aria-label="数据已过期"
    />
  </div>
</template>

<style scoped>
.serviceInfo {
  width: 83%;
  text-align: left;
  display: flex;
  flex-direction: column;
  gap: min(11px, 6cqh);
  color: var(--muted);
  font-size: min(calc(15px * var(--scale)), 22cqh);
}
.serviceInfo b {
  font-size: min(calc(29px * var(--scale)), 31cqh, 21cqw);
  color: var(--service-ink);
  line-height: 1.25;
}
.serviceInfo i {
  display: inline-block;
  width: 8px;
  height: 8px;
  border-radius: 50%;
  margin-right: 7px;
  vertical-align: middle;
}
.serviceInfo span:last-child {
  font-size: calc(12px * var(--scale));
}

.switchTrack {
  height: min(26px, 36cqh, 26cqw);
  aspect-ratio: 1.8;
  background: #80808055;
  border-radius: 99px;
  padding: 3px;
  display: flex;
}
.switchTrack.on {
  justify-content: flex-end;
  background: var(--accent);
}
.switchTrack:before {
  content: '';
  height: 100%;
  aspect-ratio: 1;
  border-radius: 100%;
  background: white;
}
.journalText {
  width: 100%;
  height: 100%;
  padding: min(12px, 10cqh);
  text-align: left;
  overflow: hidden;
  font-size: calc(14px * var(--scale));
}
.journalText pre {
  margin-top: 5px;
  font: calc(12px * var(--scale)) / 1.35 monospace;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
  color: var(--muted);
}

.tile {
  position: relative;
}
.stale {
  position: absolute;
  top: min(12px, 8cqw, 11cqh);
  right: min(12px, 8cqw, 11cqh);
  width: 6px;
  height: 6px;
  border-radius: 50%;
  background: #ffb459;
}
.tile small,
.tile :deep(.text-neutral-400) {
  color: var(--muted);
}
.tile.ring strong {
  font-size: min(15cqw, calc(min(12cqw, 12.6cqh, 36px) * var(--scale)));
}
.tile.ring .text-center > div {
  font-size: calc(min(6.1cqw, 6.3cqh, 18px) * var(--scale));
}
.tile.metric b {
  font-size: calc(clamp(12px, min(24cqh, 21cqw), 48px) * var(--scale));
}
.tile.icon,
.tile small {
  font-size: calc(13px * var(--scale));
}
.tile small {
  max-width: 100%;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
</style>
