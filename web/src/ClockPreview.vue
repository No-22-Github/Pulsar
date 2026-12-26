<script setup>
import { onMounted, onUnmounted, ref } from 'vue'
const now = ref(new Date())
const time = new Intl.DateTimeFormat(undefined, { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
const date = new Intl.DateTimeFormat('zh-CN', { weekday: 'short', month: 'short', day: 'numeric' })
let timer
function tick() {
  now.value = new Date()
  timer = setTimeout(tick, 60025 - (Date.now() % 60000))
}
onMounted(tick)
onUnmounted(() => clearTimeout(timer))
</script>
<template>
  <div class="dial">
    <time>{{ time.format(now) }}</time>
    <span>{{ date.format(now) }}</span>
  </div>
</template>
<style scoped>
.dial {
  --size: min(calc(108px * var(--scale)), 30cqw, 46cqh);
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: calc(var(--size) * 0.12);
  line-height: 1;
}
time {
  font-size: var(--size);
  font-weight: 600;
  letter-spacing: -0.035em;
  font-variant-numeric: tabular-nums;
}
span {
  color: var(--muted);
  font-size: min(calc(24px * var(--scale)), 16cqh, 12cqw, max(11px, calc(var(--size) * 0.3)));
  white-space: nowrap;
}
@container (aspect-ratio > 2.8) {
  .dial {
    --size: min(calc(108px * var(--scale)), 17cqw, 68cqh);
    flex-direction: row;
    gap: 5cqw;
  }
  span {
    font-size: min(calc(24px * var(--scale)), 16cqh, 5cqw);
  }
}
</style>
