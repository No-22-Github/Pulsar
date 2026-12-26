<script setup>
import { computed, ref, onMounted, onUnmounted } from 'vue'
const props = defineProps({
  palette: Object,
  device: Object,
  width: Number,
  centerGap: Number,
  page: Number,
  pages: Number,
  issues: Number,
})
const tick = ref(performance.now())
let timer
onMounted(() => {
  timer = setInterval(() => (tick.value = performance.now()), 1000)
})
onUnmounted(() => clearInterval(timer))
const now = computed(() => {
  const d = props.device
  const date = new Date(d.wallMillis + Math.max(0, tick.value - d.received))
  if (!Number.isFinite(date.getTime())) return { time: '', day: '' }
  const pad = (n) => String(n).padStart(2, '0')
  return {
    time: pad(date.getUTCHours()) + ':' + pad(date.getUTCMinutes()),
    day: date.getUTCMonth() + 1 + '月' + date.getUTCDate() + '日  周' + '日一二三四五六'[date.getUTCDay()],
  }
})
const name = computed(
  () => props.palette.show_page_title !== false && props.palette.page_titles?.[props.page - 1],
)
const tint = computed(() =>
  props.device.powered ? props.palette.accent : props.device.battery <= 15 ? '#ff796f' : props.palette.muted,
)
</script>
<template>
  <div class="deviceBar" :style="{ fontFamily: palette.font_family || undefined }">
    <span class="menuIcon" aria-hidden="true"></span>
    <div
      class="labels"
      :style="centerGap ? { maxWidth: width / 2 - 56 - centerGap + 'px', fontSize: '12px', gap: '6px' } : {}"
    >
      <strong
        v-if="palette.show_time !== false"
        :style="{ fontSize: width < 360 ? '17px' : centerGap ? '19px' : '21px' }"
        >{{ now.time }}</strong
      >
      <span :style="{ color: palette.muted }">{{
        [palette.show_date !== false && (!name || width > 520) ? now.day : '', name]
          .filter(Boolean)
          .join('     ')
      }}</span>
    </div>
    <span v-if="centerGap" class="grow"></span>
    <div
      v-if="palette.show_battery !== false && device.battery >= 0"
      class="power"
      :style="{ '--tint': tint }"
      :title="device.battery + '%' + (device.powered ? ' · 已接电' : '')"
    >
      <svg v-if="device.powered" width="8" height="12" viewBox="0 0 8 12" fill="var(--tint)">
        <path d="M1 0h2v4h2V0h2v4h1v3q0 2-3 2v3H3V9Q0 9 0 7V4h1z" />
      </svg>
      <div class="battery">
        <i :style="{ width: (33 * device.battery) / 100 + 'px' }" />{{ device.battery }}
      </div>
    </div>
    <span v-if="issues" :style="{ width: width < 380 ? '36px' : '52px', color: '#ffb362' }"
      >● {{ issues }}</span
    >
    <span v-if="palette.cycle_seconds > 0 && pages > 1" :style="{ width: width < 380 ? '32px' : '40px' }">{{
      device.paused ? '▶' : 'Ⅱ'
    }}</span>
  </div>
</template>
<style scoped>
.deviceBar {
  position: absolute;
  top: 16px;
  left: 12px;
  right: 12px;
  height: 40px;
  display: flex;
  align-items: center;
  text-align: center;
  font-size: 14px;
  white-space: pre;
}
.menuIcon {
  width: 19px;
  height: 2px;
  background: white;
  box-shadow:
    0 -7px white,
    0 7px white;
  margin: 0 15px 0 10px;
  flex: none;
}
.labels {
  max-width: 55%;
  display: flex;
  gap: 12px;
  align-items: center;
}
.labels strong {
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  letter-spacing: 0.035em;
}
.labels span {
  letter-spacing: 0.04em;
  overflow: hidden;
  text-overflow: ellipsis;
}
.power {
  position: relative;
  margin-left: 10px;
  width: 57px;
  flex: none;
}
.power svg {
  position: absolute;
  left: 0;
  top: 4px;
  width: 8px;
  height: 12px;
}
.battery {
  position: relative;
  margin: auto;
  width: 37px;
  height: 19px;
  border: 1px solid var(--tint);
  border-radius: 5px;
  font: bold 12px/17px sans-serif;
}
.battery i,
.battery:after {
  position: absolute;
  background: var(--tint);
}
.battery i {
  left: 1px;
  top: 1px;
  height: 15px;
  border-radius: 3px;
  opacity: 0.26;
  z-index: -1;
}
.battery {
  isolation: isolate;
}
.battery:after {
  content: '';
  right: -4px;
  top: 5px;
  width: 2px;
  height: 7px;
  border-radius: 1px;
}
</style>
