<script setup>
import { computed, onMounted, ref } from 'vue'
import { X } from 'lucide-vue-next'
import { newId } from './boardOperations.mjs'
import Preview from './Preview.vue'
const props = defineProps({ plugins: Object, blocks: Array, sources: Array, columns: Number, page: Number })
defineEmits(['close', 'add'])
const dialog = ref(null)
const local = computed(() => props.sources.find((s) => s.url === 'builtin://system'))
const entries = computed(() => {
  const half = Math.floor(props.columns / 2)
  const source = local.value || props.sources[0]
  const path = local.value ? 'cpu' : source?.url.startsWith('systemd://') ? 'state' : 'value'
  return [
    ['metric', '数值', path, half, 3],
    ['ring', '处理器', 'cpu', half, half, '%'],
    ['sparkline', '迷你趋势', path, half, 3],
    ['clock', '时钟', 'clock', half, 3],
    ['network', '网络流量', 'rx', props.columns, 2, 'KiB/s'],
    ['history', '系统历史', 'cpu', props.columns, Math.min(8, props.columns)],
    ['icon', '终端', 'terminal', half, 2],
    ['icon', '设置', 'settings', half, 2],
    ['journal', '服务日志', 'journal', props.columns, 4],
    ['toggle', '设置开关', 'oled_shift', half, 2],
    ['http_switch', 'HTTP 开关', 'enabled', half, 3],
    ['service', '服务控制', 'state', half, 3],
  ].map(([type, title, key, span_col, span_row, unit = ''], i) => ({
    id: 'sample' + i,
    type,
    title,
    path: type === 'ring' && !local.value ? path : key,
    span_col,
    span_row,
    unit,
    source: source?.name,
    page: props.page,
  })).concat(Object.entries(props.plugins).map(([type, p]) => ({
    type, id: type, title: p.title, path: local.value ? p.path : path,
    source: source?.name, unit: local.value ? p.unit : '', page: props.page,
    span_col: half, span_row: 4,
  })))
})
const sample = computed(() => {
  const trend = [12, 23, 21, 16, 20, 36, 33, 40, 35, 44]
  const info = { cpu: 44, memory: 62, rx: 121, tx: 42, cores: [0.36, 0.58, 0.24, 0.66, 0.49, 0.86] }
  return {
    'plugin:chart': { text: '44', points: trend },
    'plugin:docker': { running: 2, total: 3, containers: [
      { name: 'proxy', state: 'running', cpu: '1.2%' },
      { name: 'redis', state: 'running', cpu: '0.4%' },
      { name: 'worker', state: 'exited' },
    ] },
    sample10: { on: true },
    sample11: { text: 'active', on: true },
    sample8: { state: 'active', log: '10:20:01 Started collector\n10:21:00 Refresh complete' },
    sample0: { text: '42' },
    sample1: { text: '44' },
    sample2: { text: '44', points: trend },
    ['@' + entries.value[0].source]: {
      info,
      cpu: trend,
      memory: trend.map((v) => v + 28),
      rx: trend,
      tx: trend.slice().reverse(),
    },
  }
})
onMounted(() => dialog.value.showModal())
</script>
<template>
  <dialog
    ref="dialog"
    class="studio-dialog library"
    aria-labelledby="library-title"
    @cancel.prevent="$emit('close')"
  >
    <div class="row mb-3">
      <h2 id="library-title">组件库</h2>
      <small>示例数据 · 添加到第 {{ page }} 页</small>
      <button aria-label="关闭组件库" class="ml-auto" @click="$emit('close')"><X /></button>
    </div>
    <small v-if="!local">添加 builtin://system 数据源后可使用本机组件。</small>
    <div class="gallery">
      <button
        v-for="item in entries"
        :key="item.id"
        :aria-label="(item.type === 'http_switch' ? '添加 ' : '添加') + item.title"
        :disabled="
          blocks.length >= 64 ||
          !item.source ||
          (!local && !(item.type.startsWith('plugin:') && item.type !== 'plugin:docker') &&
            !['metric', 'ring', 'sparkline', 'journal', 'http_switch', 'service'].includes(item.type))
        "
        @click="$emit('add', { ...item, id: newId(blocks) })"
      >
        <div class="example"><Preview :card="item" :values="sample" /></div>
        <div class="row w-full">
          {{ item.title }} <small class="ml-auto">{{ item.span_col }} × {{ item.span_row }}</small>
        </div>
      </button>
    </div>
  </dialog>
</template>
<style scoped>
.library {
  width: min(800px, 96vw);
  max-height: 88dvh;
}
.gallery {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 160px), 1fr));
  gap: 8px;
}
.gallery button {
  flex-direction: column;
  min-width: 0;
  color: #eee;
}
.example {
  width: 100%;
  height: 138px;
  container-type: size;
}
</style>
