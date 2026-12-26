<script setup>
import { ref, onMounted, onUnmounted, computed, watch } from 'vue'
import { sourceProblem } from './sources.js'
const props = defineProps({
  sources: Array, existing: Object, single: Boolean, available: Number, page: Number,
  readFields: Function, saved: Boolean,
})
const emit = defineEmits(['close', 'add'])
const dialog = ref(null)
const draft = ref(props.existing ? { ...props.existing } : {
  name: 'source_' + crypto.getRandomValues(new Uint32Array(1))[0].toString(16), url: '', interval: 30,
})
const issue = computed(() => props.existing ? '' : sourceProblem(draft.value, props.sources))
const json = computed(() => /^https?:\/\//i.test(draft.value.url))
const sample = ref(''), search = ref(''), picked = ref([]), loading = ref(false)
const catalog = ref({}), message = ref('')
const labels = { number: '数值', string: '文本', boolean: '布尔' }
const visibleFields = computed(() => (catalog.value.fields || []).filter(f =>
  f.path.toLowerCase().includes(search.value.trim().toLowerCase())))
const limit = computed(() => props.single ? 1 : props.available)
let closed = false
onUnmounted(() => { closed = true })
onMounted(() => {
  dialog.value.showModal()
  if (props.saved) discover(false)
})
function reset() {
  search.value = ''
  picked.value = []
  message.value = ''
  catalog.value = {}
}
watch(() => draft.value.url, reset)
async function discover(refresh) {
  if (!props.saved || loading.value) return
  reset()
  loading.value = true
  try {
    let data = await props.readFields(draft.value.name, refresh)
    for (let i = 0; data.pending && i < 34; i++) {
      await new Promise(resolve => setTimeout(resolve, 400))
      if (closed) return
      data = await props.readFields(draft.value.name, false)
    }
    if (data.pending) throw Error('请求超时，请稍后重试')
    if (data.error) throw Error(data.error)
    catalog.value = data
  } catch (e) {
    message.value = e.message
  } finally {
    loading.value = false
  }
}
// Samples never leave this dialog or enter the TOML draft.
function parseSample() {
  reset()
  const fields = []
  let remaining = 2048, truncated = false
  function visit(value, path = []) {
    if (--remaining < 0 || path.length > 12 || path.join('.').length > 256 || fields.length >= 256) {
      truncated = true
      return
    }
    if (value == null) return
    if (typeof value !== 'object') {
      if (path.length) fields.push({ path: path.join('.'), type: typeof value })
      return
    }
    const keys = Object.keys(value)
    for (const key of keys) {
      if (remaining <= 0 || fields.length >= 256 || (Array.isArray(value) && Number(key) >= 8)) {
        truncated = true
        break
      }
      if (!/^[\p{L}\p{N}_-]{1,64}$/u.test(key) ||
          /token|secret|password|passwd|authorization|api[_-]?key|cookie|credential|private[_-]?key/i.test(key)) continue
      visit(value[key], [...path, key])
    }
  }
  try {
    if (new Blob([sample.value]).size > 1048576) throw Error()
    visit(JSON.parse(sample.value))
    catalog.value = { fields, truncated }
    sample.value = ''
  } catch {
    message.value = '请粘贴 1 MiB 以内的有效 JSON。'
  }
}
function submit() {
  if (issue.value || (props.existing && !picked.value.length) || picked.value.length > limit.value) return
  emit('add', { ...draft.value }, picked.value)
}
</script>
<template>
  <dialog ref="dialog" class="studio-dialog fields-dialog" aria-labelledby="source-title"
          @cancel.prevent="emit('close')">
    <form @submit.prevent="submit">
      <h2 id="source-title">{{ existing ? (single ? '选择字段' : '从字段创建卡片') : '添加数据源' }}</h2>
      <template v-if="!existing">
        <div class="pair">
          <label>名称<input required v-model.trim="draft.name" /></label>
          <label>间隔（秒）<input required type="number" min="1" max="86400" v-model.number="draft.interval" /></label>
        </div>
        <label>地址<input autofocus required v-model.trim="draft.url" placeholder="https://example.com/status" /></label>
        <small>{{ draft.url && issue ? issue : '支持 HTTP(S) JSON、systemd://docker.service 和 builtin://system。' }}</small>
      </template>
      <template v-if="json">
        <div class="row mt-3" v-if="existing">
          <b class="break-all">{{ draft.name }}</b>
          <button v-if="saved" class="ml-auto active" type="button" :disabled="loading" @click="discover(true)">
            {{ loading ? '读取中…' : catalog.fields ? '重新读取' : '读取设备字段' }}
          </button>
        </div>
        <small class="block mt-2">{{ saved
          ? '仅显示字段路径和类型。刷新时同源卡片共享一次请求。'
          : '可用 JSON 样例选字段，或先保存到设备，再从数据源读取。' }}</small>
        <details class="my-3" :open="!saved && !catalog.fields">
          <summary class="cursor-pointer text-neutral-300">粘贴 JSON 样例</summary>
          <textarea v-model="sample" rows="4" aria-label="JSON 样例" spellcheck="false" placeholder='{"weather":{"temperature":23}}' />
          <div class="row"><small>样例只在浏览器内解析。</small>
            <button class="active ml-auto" type="button" :disabled="loading || !sample.trim()" @click="parseSample">解析字段</button>
          </div>
        </details>
        <div v-if="message" role="alert" class="text-amber-300">{{ message }}</div>
        <template v-if="catalog.fields?.length">
          <input v-model="search" aria-label="搜索字段" placeholder="搜索字段路径" />
          <div class="field-list my-2">
            <label v-for="f in visibleFields" :key="f.path" class="field-option">
              <input v-if="single" type="radio" name="path" :checked="picked[0] === f.path" @change="picked = [f.path]" />
              <input v-else type="checkbox" :value="f.path" v-model="picked"
                     :disabled="picked.length >= limit && !picked.includes(f.path)" />
              <code>{{ f.path }}</code><small>{{ labels[f.type] }}</small>
            </label>
            <small v-if="!visibleFields.length">没有匹配的字段</small>
          </div>
          <small v-if="!single">已选 {{ picked.length }} 项 · 添加到第 {{ page }} 页，最多还能添加 {{ available }} 张。</small>
          <small v-if="catalog.truncated" class="block">仅展示部分字段，每个数组取前 8 项。也可手填完整路径。</small>
        </template>
        <small v-else-if="catalog.fields">未找到可选的标量字段，可在卡片中手填路径。</small>
      </template>
      <div class="row justify-end mt-5">
        <button type="button" @click="emit('close')">取消</button>
        <button class="save" type="submit" :disabled="!!issue || loading || (!!existing && !picked.length)">
          {{ single ? '应用字段' : picked.length || existing ? '添加 ' + picked.length + ' 张卡片' : '确认添加' }}
        </button>
      </div>
    </form>
  </dialog>
</template>
<style scoped>
.fields-dialog { width: min(520px, 94vw); max-height: 90dvh; overflow-y: auto; }
.field-list { max-height: min(32dvh, 300px); overflow-y: auto; border-block: 1px solid #363636; }
.field-option { display: flex; align-items: center; gap: 10px; padding: 10px 6px; margin: 0; cursor: pointer; }
.field-option:hover { background: #252525; }
.field-option input { width: 16px; margin: 0; padding: 0; accent-color: #8ed3b6; }
.field-option code { overflow-wrap: anywhere; color: #eee; }
.field-option small { margin-left: auto; flex-shrink: 0; }
</style>
