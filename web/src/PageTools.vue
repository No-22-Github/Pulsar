<script setup>
import { ref, nextTick } from 'vue'
import { Pencil, Plus, Copy, ArrowLeft, ArrowRight, Trash2 } from 'lucide-vue-next'
defineProps({ titles: Array, page: Number, count: Number, total: Number, size: Number })
defineEmits(['go', 'add', 'duplicate', 'swap', 'remove', 'rename'])
const renaming = ref(false)
const field = ref()
function rename() {
  renaming.value = true
  nextTick(() => field.value.select())
}
</script>

<template>
  <div class="row mb-2">
    <b>看板页面</b>
    <button
      class="ml-auto"
      title="复制整页"
      aria-label="复制整页"
      :disabled="!size || count >= 12 || total + size > 64"
      @click="$emit('duplicate')"
    >
      <Copy />
    </button>
    <button
      title="新建页面并添加卡片"
      aria-label="新建页面并添加卡片"
      :disabled="count >= 12 || total >= 64"
      @click="$emit('add')"
    >
      <Plus />
    </button>
  </div>
  <div class="flex gap-1 flex-wrap mb-2">
    <button
      v-for="n in count"
      :key="n"
      class="max-w-full"
      :title="titles[n - 1]"
      :aria-current="page === n ? 'page' : undefined"
      :class="{ active: page === n }"
      @click="$emit('go', n)"
    >
      <span class="truncate">{{ titles[n - 1] || '第 ' + n + ' 页' }}</span>
    </button>
  </div>
  <input
    v-if="renaming"
    ref="field"
    aria-label="页面名称"
    maxlength="40"
    placeholder="留空使用默认页名"
    :value="titles[page - 1] || ''"
    @input="$emit('rename', $event.target.value)"
    @blur="renaming = false"
    @keydown.enter="$event.target.blur()"
  />
  <div class="row mb-5">
    <button title="重命名本页" aria-label="重命名本页" @click="rename"><Pencil /></button>
    <template v-if="count > 1">
      <button
        aria-label="页面前移"
        title="页面前移"
        :disabled="page === 1"
        @click="$emit('swap', page - 1)"
      >
        <ArrowLeft />
      </button>
      <button
        aria-label="页面后移"
        title="页面后移"
        :disabled="page === count || (!size && page === count - 1)"
        @click="$emit('swap', page + 1)"
      >
        <ArrowRight />
      </button>
      <button
        aria-label="删除本页"
        title="删除本页"
        class="ml-auto"
        :disabled="size === total"
        @click="$emit('remove')"
      >
        <Trash2 />
      </button>
    </template>
  </div>
</template>
