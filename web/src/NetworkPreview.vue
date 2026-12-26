<script setup>
import { useBox } from './useBox.js'
import { network, speed } from './adaptive.mjs'

const props = defineProps({ title: String, samples: Object, scale: Number })
const { el, plan } = useBox((w, h) => network(w, h, props.scale))
function points(key) {
  const data = props.samples[key] || []
  const lo = Math.min(...data),
    range = Math.max(0.1, Math.max(...data) - lo)
  return data
    .map((v, i) => [(100 * i) / Math.max(1, data.length - 1), 37 - ((v - lo) * 34) / range].join(','))
    .join(' ')
}
</script>
<template>
  <div class="net-body" ref="el" :data-layout="plan.strip ? 'strip' : plan.side ? 'side' : 'stack'">
    <div
      class="absolute font-bold truncate"
      v-if="plan.title"
      :style="{
        left: plan.pad + 'px',
        top: plan.strip ? '50%' : plan.pad + 'px',
        transform: plan.strip ? 'translateY(-50%)' : '',
        fontSize: plan.titleSize + 'px',
        width: plan.titleW + 'px',
      }"
    >
      {{ title }}
    </div>
    <div
      class="absolute"
      v-for="(key, i) in ['rx', 'tx']"
      :key="key"
      :style="{
        left: plan.boxes[i].x + 'px',
        top: plan.boxes[i].y + 'px',
        height: plan.boxes[i].h + 'px',
        width: plan.boxes[i].w + 'px',
        paddingTop: plan.offset + 'px',
        color: i ? '#ff9800' : '#00e676',
      }"
    >
      <div
        v-if="plan.label"
        class="text-neutral-400"
        :style="{ fontSize: plan.label + 'px', lineHeight: 1.45 }"
      >
        {{ i ? '↑ Upload' : '↓ Download' }}
      </div>
      <div
        class="font-bold"
        :style="{
          fontSize: Math.min(plan.number, plan.boxes[i].w / (plan.label ? 6.2 : 7.6)) + 'px',
          lineHeight: 1.24,
        }"
      >
        {{ plan.label ? '' : i ? '↑ ' : '↓ ' }}{{ speed(samples.info?.[key]) }}
      </div>
      <svg
        v-if="plan.trend"
        class="absolute bottom-0 w-full h-[43%]"
        viewBox="0 0 100 40"
        preserveAspectRatio="none"
      >
        <polyline
          :points="points(key)"
          stroke="currentColor"
          vector-effect="non-scaling-stroke"
          stroke-width="1.6"
          fill="none"
        />
      </svg>
    </div>
  </div>
</template>
