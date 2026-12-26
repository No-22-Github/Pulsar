<script setup>
import { onMounted, ref } from 'vue'
import { X, Check, History, Trash2 } from 'lucide-vue-next'
defineProps({ rows: Array, index: Number, saved: String, cached: Boolean })
defineEmits(['jump', 'close', 'clear'])
const dialog = ref(null)
const time = new Intl.DateTimeFormat('zh-CN', {
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
  hour12: false,
})
onMounted(() => {
  dialog.value.showModal()
  dialog.value.querySelector('[aria-current]')?.scrollIntoView({ block: 'nearest' })
})
</script>
<template>
  <dialog
    class="studio-dialog history-dialog"
    ref="dialog"
    aria-labelledby="history-title"
    @cancel.prevent="$emit('close')"
  >
    <div class="row">
      <History :size="18" />
      <h2 id="history-title">操作历史</h2>
      <button class="ml-auto" aria-label="关闭历史" @click="$emit('close')"><X /></button>
    </div>
    <p>选择一步回到当时的草稿。保存后才会更新设备。</p>
    <div class="steps">
      <button
        v-for="(item, i) in rows"
        :key="i"
        :class="{ later: i > index }"
        :aria-current="i === index ? 'step' : undefined"
        @click="$emit('jump', i)"
      >
        <Check v-if="i === index" /><span v-else class="num">{{ i }}</span>
        <span class="truncate">{{ item.label }}</span>
        <small v-if="item.text === saved" class="tag">设备版本</small>
        <time>{{ time.format(item.at) }}</time>
      </button>
    </div>
    <div class="row">
      <small>{{ cached ? '本标签页保留最多 60 步' : '存储空间不足，仅保留在内存中' }}</small>
      <button class="ml-auto" :disabled="rows.length === 1" @click="$emit('clear')">
        <Trash2 />清空记录
      </button>
    </div>
  </dialog>
</template>
<style scoped>
.history-dialog {
  width: min(460px, 95vw);
}
p {
  margin: 6px 0 14px;
}
.steps {
  max-height: 52dvh;
  overflow: auto;
  margin: 0 -6px 12px;
  padding: 4px;
  border-block: 1px solid #333;
}
.steps button {
  width: 100%;
  padding: 11px 9px;
  justify-content: flex-start;
  color: #ddd;
}
button[aria-current] {
  background: #25332f;
  color: #a1ebcc;
}
.num,
time {
  font-size: 11px;
  font-variant-numeric: tabular-nums;
  color: #999;
}
.num {
  width: 16px;
  flex: none;
}
time {
  margin-left: auto;
}
.tag {
  font-size: 11px;
  color: #7edab6;
}
.later {
  opacity: 0.6;
}
</style>
