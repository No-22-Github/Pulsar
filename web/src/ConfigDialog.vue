<script setup>
import { onMounted, ref } from 'vue'
import { X, Pencil } from 'lucide-vue-next'

const props = defineProps({ initial: String, apply: Function })
const emit = defineEmits(['close'])
const dialog = ref(null)
const editing = ref(false)
const raw = ref(props.initial)
const problem = ref('')
const checking = ref(false)
onMounted(() => dialog.value.showModal())

function close() {
  if (!checking.value) emit('close')
}
async function accept() {
  checking.value = true
  try {
    await props.apply(raw.value)
    emit('close')
  } catch (e) {
    problem.value = e.message
  } finally {
    checking.value = false
  }
}
</script>
<template>
  <dialog
    ref="dialog"
    class="studio-dialog config-dialog"
    aria-labelledby="config-title"
    @cancel.prevent="close"
  >
    <div class="row">
      <h2 id="config-title">看板配置</h2>
      <small>board.toml · {{ editing ? '编辑草稿' : '只读预览' }}</small>
      <button class="ml-auto" aria-label="关闭配置" :disabled="checking" @click="close"><X /></button>
    </div>
    <textarea
      v-model="raw"
      class="raw"
      :readonly="!editing || checking"
      aria-label="TOML"
      spellcheck="false"
      wrap="off"
      @input="problem = ''"
    />
    <div role="alert" v-if="problem" class="notice">{{ problem }}</div>
    <div class="row flex-wrap">
      <small class="mr-auto">{{
        editing
          ? '应用后可继续调整看板。点击「保存到设备」才会写入手机。'
          : '包含所有页面、卡片、数据源和显示设置。'
      }}</small>
      <button :disabled="checking" @click="close">{{ editing ? '取消' : '返回看板' }}</button>
      <button v-if="!editing" class="active" @click="editing = true"><Pencil />编辑 TOML</button>
      <button v-else class="save" :disabled="checking || raw === initial" @click="accept">
        {{ checking ? '正在校验' : '应用到草稿' }}
      </button>
    </div>
  </dialog>
</template>
