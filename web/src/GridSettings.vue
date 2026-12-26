<script setup>
import { computed, ref } from 'vue'
import { Grid2x2, X } from 'lucide-vue-next'
import { columnPlan, recommendedGrid } from './grid.mjs'

const props = defineProps({ display: Object, blocks: Array, screen: Object })
const emit = defineEmits(['open', 'close'])
const dialog = ref(null)
const columns = ref(8)
const rows = ref(0)
const rescale = ref(false)
const recommended = computed(() => recommendedGrid(props.screen, props.display.scale))
const plan = computed(() =>
  columnPlan(props.blocks, props.display.grid_columns, columns.value, rescale.value)
)
function open() {
  columns.value = props.display.grid_columns
  rows.value = props.display.grid_rows || 0
  rescale.value = false
  emit('open')
  dialog.value.showModal()
}
function suggest() {
  columns.value = recommended.value.columns
  rows.value = recommended.value.rows
  rescale.value = true
}
function apply() {
  if (plan.value.conflict) return
  plan.value.changes.forEach((change, index) => Object.assign(props.blocks[index], change))
  props.display.grid_columns = columns.value
  if (rows.value || props.display.grid_rows) props.display.grid_rows = rows.value
  dialog.value.close()
}
</script>

<template>
  <button title="网格设置" aria-label="网格设置" @click="open">
    <Grid2x2 />
    {{ display.grid_columns }} 列 · {{ display.grid_rows ? display.grid_rows + ' 行' : '自动行高' }}
  </button>
  <dialog ref="dialog" class="studio-dialog" aria-labelledby="grid-title" @close="emit('close')">
    <div class="row">
      <h2 id="grid-title">网格设置</h2>
      <button class="ml-auto" aria-label="关闭网格设置" @click="dialog.close()"><X /></button>
    </div>
    <div v-if="recommended" class="row mt-3">
      <small
        >屏幕 {{ screen.physicalWidth || screen.width }} ×
        {{ screen.physicalHeight || screen.height }}</small
      >
      <button class="active ml-auto" @click="suggest">
        使用推荐值 {{ recommended.columns }} × {{ recommended.rows }}
      </button>
    </div>
    <div class="grid grid-cols-2 gap-3">
      <label
        >竖屏列数
        <select aria-label="网格列数" v-model="columns">
          <option v-for="n in 13" :key="n" :value="n + 3">{{ n + 3 }} 列</option>
        </select>
      </label>
      <label
        >单屏行数
        <select aria-label="网格行数" v-model="rows">
          <option :value="0">自动行高</option>
          <option v-for="n in 37" :key="n" :value="n + 3">{{ n + 3 }} 行</option>
        </select>
      </label>
    </div>
    <small>所有页面共用。横屏自动增加列数并适配单屏，仅左右翻页。竖屏可上下滚动。</small>
    <label v-if="columns !== display.grid_columns" class="row">
      <input type="checkbox" v-model="rescale" />按列数等比调整卡片宽度和横向位置
    </label>
    <div v-if="plan.conflict" role="alert" class="notice mt-3">
      第 {{ plan.conflict.page || 1 }} 页的「{{ plan.conflict.title }}」{{
        rescale ? '缩放后不足一列，请增加列数。' : '超出网格，请启用等比调整或先移动卡片。'
      }}
    </div>
    <div class="row mt-5 justify-end">
      <button @click="dialog.close()">取消</button>
      <button class="save" :disabled="!!plan.conflict" @click="apply">应用到草稿</button>
    </div>
  </dialog>
</template>
