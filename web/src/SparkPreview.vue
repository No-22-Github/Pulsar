<script setup>
import { computed, useId } from 'vue'
const props = defineProps({ card: Object, row: Object })
const gradient = useId()
const hasSample = computed(
  () => props.row.text != null && props.row.text !== '' && Number.isFinite(Number(props.row.text)),
)
const plot = computed(() => {
  const r = props.row
  const useHour = r.hour?.length > 1 || (r.hour?.length && !(r.points?.length > 1))
  const samples = (useHour ? r.hour : r.points || []).slice()
  const last = r.number ?? Number(r.text)
  if (hasSample.value && last !== samples.at(-1)) samples.push(last)
  if (samples.length < 2) return null
  const high = Math.max(...samples),
    low = Math.min(...samples)
  const span = Math.max(0.1, high - low)
  const points = samples.map((n, i) => [
    (300 * i) / (samples.length - 1),
    50 - ((n - (low + high) / 2) / span) * 85,
  ])
  return { line: points.map((p) => p.join(',')).join(' '), end: points.at(-1)[1] }
})
const reading = computed(() =>
  hasSample.value
    ? [props.row.text, props.card.unit].filter((v) => v != null && v !== '').join(' ')
    : '—',
)
</script>
<template>
  <div class="spark">
    <div class="copy">
      <div class="caption">
        <span class="truncate">{{ card.title }}</span
        ><span class="window" v-if="row.hour?.length && !row.stale">1h</span>
      </div>
      <div class="reading" :style="{ '--length': Math.max(3, reading.length) }">{{ reading }}</div>
    </div>
    <div class="plot">
      <svg v-if="plot" viewBox="0 0 300 100" preserveAspectRatio="none" aria-hidden="true">
        <defs>
          <linearGradient :id="gradient" x1="0" y1="0" x2="0" y2="1">
            <stop stop-color="currentColor" stop-opacity=".36" />
            <stop offset="1" stop-color="currentColor" stop-opacity="0" />
          </linearGradient>
        </defs>
        <polygon :points="'0,100 ' + plot.line + ' 300,100'" :fill="'url(#' + gradient + ')'" />
        <polyline
          :points="plot.line"
          stroke="currentColor"
          fill="none"
          stroke-width="2.1"
          stroke-linejoin="round"
          vector-effect="non-scaling-stroke"
        />
      </svg>
      <i v-if="plot" :style="{ top: plot.end + '%' }"></i>
      <span v-else>{{ hasSample ? 'Collecting…' : 'No data' }}</span>
    </div>
  </div>
</template>
<style scoped>
.spark {
  width: 100%;
  height: 100%;
  padding: min(20px, 8.5cqw, 11cqh);
  display: grid;
  grid-template-rows: 58% 42%;
  grid-template-columns: minmax(0, 1fr);
  text-align: left;
  line-height: 1.1;
}
.copy,
.plot {
  min-width: 0;
  min-height: 0;
  container-type: size;
}
.copy {
  display: grid;
  grid-template-rows: 37% 63%;
  grid-template-columns: minmax(0, 1fr);
}
.caption,
.plot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  color: var(--muted);
  font-size: min(calc(14px * var(--scale)), 30cqh);
}
.window {
  font-size: 0.86em;
}
.reading {
  align-self: center;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  font-size: min(calc(52px * var(--scale)), 50cqh, calc(156cqw / var(--length)));
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.plot {
  position: relative;
  margin: 3px;
}
.plot span {
  font-size: min(calc(12px * var(--scale)), 65cqh, 16cqw);
}
svg {
  width: 100%;
  height: 100%;
  color: var(--accent);
}
i {
  position: absolute;
  width: 5px;
  height: 5px;
  background: var(--accent);
  border-radius: 50%;
  right: 0;
  transform: translate(50%, -50%);
}
@container (width <= 120px) {
  .window {
    display: none;
  }
}
@container (aspect-ratio > 2.25) {
  .spark {
    grid-template-columns: 46% 47%;
    column-gap: 7%;
    grid-template-rows: 100%;
  }
}
</style>
