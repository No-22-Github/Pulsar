<script setup>
import { computed } from 'vue'
import { Download, RefreshCw } from 'lucide-vue-next'
import { segments, status } from './health.mjs'
const props = defineProps({
  card: Object,
  row: Object,
  timeline: Object,
  locked: Boolean,
  pending: Boolean,
})
const seconds = defineModel('seconds')
defineEmits(['refresh'])
const lines = computed(() => segments(props.timeline, 240, 76))
const limits = computed(() => ['alert_below', 'alert_above'].map(key => props.card[key]).filter(Number.isFinite))
const savedLimits = computed(() => ['alert_below', 'alert_above'].every(
  key => props.card[key] === props.timeline?.limits?.[key]))
function y(value) {
  const { max, min } = props.timeline
  return max === min ? 38 : 6 + (max - value) * 64 / (max - min)
}
function download() {
  const data = props.timeline
  // Keep the CSV numeric. Neither remote text nor user-controlled headers belong here.
  const rows = data.times.map((t, i) => [new Date(t * 1000).toISOString(), data.counts[i],
    data.lows[i], data.values[i], data.highs[i]].join(','))
  const link = document.createElement('a')
  link.download = props.card.id + '-' + seconds.value + 's.csv'
  link.href = URL.createObjectURL(new Blob(['last_sample_utc,count,min,mean,max\r\n', rows.join('\r\n')],
    { type: 'text/csv' }))
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 1000)
}
const updating = computed(() => props.pending || props.row?.refreshing)
const warning = computed(() => status(props.card, props.row))
function when(time, full = false) {
  const date = new Date(time * 1000)
  return full
    ? date.toLocaleString()
    : date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })
}
function numeric(value) {
  return Number.isFinite(value) ? value.toLocaleString(undefined, { maximumSignificantDigits: 5 }) : '—'
}
</script>

<template>
  <div class="row mt-6">
    <b>设备趋势</b>
    <select class="ml-auto !w-24" v-model="seconds" aria-label="趋势时间范围">
      <option :value="300">5 分钟</option>
      <option :value="3600">1 小时</option>
      <option :value="86400">24 小时</option>
    </select>
    <button v-if="timeline?.count && timeline?.counts" title="导出分段统计 CSV"
            aria-label="导出分段统计 CSV" @click="download"><Download /></button>
    <button
      title="刷新设备数据"
      aria-label="刷新设备数据"
      :disabled="locked || updating"
      @click="$emit('refresh')"
    >
      <RefreshCw :class="{ 'animate-spin': updating }" />
    </button>
  </div>
  <div class="my-2 text-xs text-neutral-400">
    {{ updating ? '正在刷新' : row?.time ? '更新于 ' + when(row.time, true) : '暂无采样' }}
    <div class="text-amber-300 break-words" v-if="warning">
      {{ warning }}{{ row?.error ? ' · ' + row.error : '' }}
    </div>
    <div v-if="locked">先同步看板，再手动刷新设备数据。</div>
  </div>
  <template v-if="timeline?.count && lines.length">
    <svg viewBox="0 0 240 76" class="w-full" aria-label="设备趋势图">
      <path d="M4 6H236 M4 38H236 M4 70H236" stroke="#333" />
      <line v-for="(limit, i) in limits.filter(n => n >= timeline.min && n <= timeline.max)"
            :key="'limit'+i" x1="4" x2="236" :y1="y(limit)" :y2="y(limit)"
            stroke="#f0b866" stroke-dasharray="3 3" />
      <g v-for="(line, i) in lines" :key="i">
        <template v-if="timeline.lows">
          <line v-for="p in line" :key="p.i" :x1="p.x" :x2="p.x" :y1="y(timeline.lows[p.i])"
                :y2="y(timeline.highs[p.i])" stroke="#779ac4" stroke-opacity=".65" />
        </template>
        <circle v-if="line.length === 1" :cx="line[0].x" :cy="line[0].y" r="2" fill="#a0c9ff" />
        <polyline
          v-else
          :points="line.map((p) => p.x + ',' + p.y).join(' ')"
          fill="none"
          stroke="#a0c9ff"
          stroke-width="1.4"
        />
      </g>
    </svg>
    <small class="row justify-between"
      ><span :title="when(timeline.start, true)">{{ when(timeline.start) }}</span
      ><span>{{ timeline.count }} 个样本</span
      ><span :title="when(timeline.end, true)">{{ when(timeline.end) }}</span></small
    >
    <div v-if="limits.length" class="mt-2 text-xs">
      <small v-if="!savedLimits">保存后将按新阈值重新统计。</small>
      <template v-else>
        <div :class="timeline.lastAlert ? 'text-amber-300' : 'text-neutral-400'">
          超限样本 {{ timeline.below + timeline.above }} / {{ timeline.count }}
          <span v-if="timeline.lastAlert"> · 最近 {{ when(timeline.lastAlert) }}</span>
        </div>
        <small v-if="timeline.lastAlert">低于下限 {{ timeline.below }} · 高于上限 {{ timeline.above }}</small>
      </template>
    </div>
    <div class="grid grid-cols-3 mt-3 gap-2">
      <div v-for="(label, k) in { min: '最低', mean: '平均', max: '最高' }" :key="k" class="break-all">
        <small class="block">{{ label }}</small
        >{{ numeric(timeline[k]) }}{{ card.unit }}
      </div>
    </div>
  </template>
  <small v-else>暂无数值趋势</small>
</template>
