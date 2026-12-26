<script setup>
import { computed } from 'vue'
import { useBox } from './useBox.js'
import { historyLayout, reading } from './adaptive.mjs'

const props = defineProps({ title: String, samples: Object, scale: Number })
const { el, plan } = useBox((w, h) => historyLayout(w, h, props.scale))
const series = [
  ['cpu', 'CPU Usage', 'CPU', '#ff5252'],
  ['memory', 'Memory Usage', 'RAM', '#2196f3'],
  ['rx', 'Network I/O', 'Net', '#00e676'],
]
const peak = computed(
  () => (Math.max(0, ...(props.samples.rx || []), ...(props.samples.tx || [])) || 10) * 1.1,
)
function line(key) {
  const s = props.samples
  const data = s[key] || []
  const max = key === 'rx' || key === 'tx' ? peak.value : 100
  return data
    .map((v, i) => [(300 * i) / Math.max(1, data.length - 1), 58 - (56 * v) / max].join(','))
    .join(' ')
}
</script>
<template>
  <div class="history-frame" ref="el">
    <div
      class="history-content"
      :class="{ summary: plan.summary, detailed: !plan.compact }"
      :style="{
        padding: plan.pad + 'px',
        rowGap: plan.gap + 'px',
        columnGap: plan.columnGap + 'px',
        gridTemplateColumns: 'repeat(' + plan.columns + ', minmax(0,1fr))',
        gridTemplateRows: (plan.title ? 'auto ' : '') + 'repeat(' + 3 / plan.columns + ', minmax(0,1fr))',
      }"
    >
      <strong v-if="plan.title" class="truncate" :style="{ fontSize: plan.titleSize + 'px' }">{{
        title
      }}</strong>
      <div class="plot" v-for="[key, label, short, color] in series" :key="key" :style="{ '--ink': color }">
        <div class="caption">
          <span v-if="plan.labels" class="truncate">{{ plan.short ? short : label }}</span>
          <span v-if="plan.values" class="reading">{{
            reading(
              key,
              samples.info || {},
              (el?.clientWidth - 2 * plan.pad - (plan.columns - 1) * plan.columnGap) / plan.columns,
            )
          }}</span>
        </div>
        <small v-if="!plan.compact">Max: {{ key === 'rx' ? peak.toFixed(1) + ' KB/s' : '100%' }}</small>
        <svg v-if="!plan.summary" viewBox="0 0 300 60" preserveAspectRatio="none">
          <path
            d="M0 1H300 M0 30H300 M0 59H300"
            stroke="currentColor"
            stroke-opacity=".095"
            vector-effect="non-scaling-stroke"
          />
          <polyline v-if="key === 'rx'" :points="line('tx')" stroke="#ff9800" />
          <polyline :points="line(key)" :stroke="color" />
        </svg>
        <small v-if="!plan.compact">0</small>
        <small v-if="!plan.compact && key === 'rx'" class="legend"><i />Down<i />Up</small>
      </div>
    </div>
  </div>
</template>
<style scoped>
.history-frame,
.history-content {
  width: 100%;
  height: 100%;
  text-align: left;
}
.history-content {
  display: grid;
  line-height: 1.3;
}
strong {
  grid-column: 1/-1;
}
.plot {
  display: grid;
  grid-template: auto minmax(0, 1fr) / minmax(0, 1fr);
  min-width: 0;
  min-height: 0;
}
.caption {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 4px;
  font-size: calc(clamp(10px, 4cqw, 12px) * var(--scale));
  color: var(--muted);
  min-width: 0;
}
.reading {
  color: var(--ink);
  font-variant-numeric: tabular-nums;
  font-size: calc(clamp(9px, 3.7cqw, 12px) * var(--scale));
}
.detailed .plot {
  grid-template-rows: calc(19px * var(--scale)) calc(19px * var(--scale)) minmax(0, 1fr) calc(
      14px * var(--scale)
    );
}
.detailed .plot:last-child {
  grid-template-rows: calc(19px * var(--scale)) calc(19px * var(--scale)) minmax(0, 1fr) calc(
      14px * var(--scale)
    ) auto;
}
.plot small {
  color: var(--muted);
  font-size: calc(10px * var(--scale));
  overflow: hidden;
  white-space: nowrap;
}
.plot small:not(.legend) {
  opacity: 0.65;
}
.legend {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
}
.legend i {
  width: 9px;
  height: 9px;
  background: #00e676;
}
.legend i:last-child {
  background: #ff9800;
}
.summary .plot {
  grid-template-rows: 1fr;
}
.summary .caption,
.summary .reading {
  font-size: calc(clamp(6px, min(9cqw, 16cqh), 12px) * var(--scale));
}
svg {
  display: block;
  width: 100%;
  height: 100%;
  min-height: 0;
  min-width: 0;
}
polyline {
  vector-effect: non-scaling-stroke;
  fill: none;
  stroke-width: 1.6;
  stroke-linejoin: round;
}
</style>
