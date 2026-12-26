<script setup>
import { computed, ref } from 'vue'
import { Upload, RotateCcw } from 'lucide-vue-next'
import { palettes, declarations, setDeclaration } from './appearance.mjs'

const props = defineProps({
  display: { type: Object, required: true },
  card: Object,
  fonts: Array,
  upload: Function,
})
const globalColors = {
  background: '底色',
  surface: '卡片',
  foreground: '文字',
  muted: '辅助',
  accent: '强调',
}
const localColors = { 'background-color': '背景', color: '文字', 'border-color': '边框' }
const css = computed(() => declarations(props.card?.css))
const colors = computed(() => ({ ...palettes.经典, ...props.display }))
const localDefaults = computed(() => ({
  'background-color': colors.value.surface,
  color: colors.value.foreground,
  'border-color': colors.value.muted,
}))
const target = computed(() => props.card || props.display)
const size = computed(() => target.value.font_scale || props.display.font_scale || 1)
const radius = computed(() => parseInt(css.value['border-radius'] ?? props.display.radius ?? 12))
const uploading = ref(false)
const file = ref(null)
const error = ref('')
function update(key, value) {
  if (!props.card) {
    props.display[key] = value
    return
  }
  props.card.css = setDeclaration(props.card.css, key, value)
}
async function send() {
  const image = file.value.files[0]
  if (!image) return
  file.value.value = ''
  if (image.size > 8 * 1024 * 1024) {
    error.value = '请选择不超过 8 MB 的图片'
    return
  }
  uploading.value = true
  error.value = ''
  const display = props.display
  try {
    display.wallpaper = await props.upload(image)
  } catch (e) {
    error.value = e.message || '图片上传失败'
  } finally {
    uploading.value = false
  }
}
</script>
<template>
  <section class="appearance">
    <template v-if="!card">
      <div class="heading">配色</div>
      <div class="presets">
        <button
          v-for="(palette, name) in palettes"
          :key="name"
          type="button"
          :aria-pressed="Object.keys(globalColors).every((k) => colors[k] === palette[k])"
          :style="{ background: palette.surface, color: palette.foreground }"
          @click="Object.assign(display, palette)"
        >
          <i :style="{ background: palette.accent }"></i>{{ name }}
        </button>
      </div>
    </template>
    <div class="swatches">
      <div v-for="(label, key) in card ? localColors : globalColors" :key="key">
        <label>
          {{ label }}
          <input
            type="color"
            :value="card ? css[key] || localDefaults[key] : colors[key]"
            @input="update(key, $event.target.value)"
          />
        </label>
        <button
          v-if="card"
          type="button"
          :disabled="!css[key]"
          :title="'重置' + label"
          @click.prevent="update(key, null)"
        >
          <RotateCcw />
        </button>
      </div>
    </div>
    <div class="setting">
      <label
        >圆角 <span>{{ radius }} px</span>
        <input
          type="range"
          min="0"
          max="48"
          :value="radius"
          @input="
            card
              ? update('border-radius', $event.target.value + 'px')
              : (display.radius = +$event.target.value)
          "
        />
      </label>
      <button
        v-if="card"
        type="button"
        :disabled="!css['border-radius']"
        title="重置圆角"
        @click="update('border-radius', null)"
      >
        <RotateCcw />
      </button>
    </div>
    <label
      >字体
      <input
        list="device-fonts"
        maxlength="128"
        :value="target.font_family || ''"
        :placeholder="card ? '跟随全局' : '设备默认'"
        @input="target.font_family = $event.target.value"
      />
      <datalist id="device-fonts"><option v-for="name in fonts" :key="name" :value="name" /></datalist>
    </label>
    <div class="setting">
      <label
        >字号 <span>{{ Math.round(size * 100) }}%</span>
        <input
          type="range"
          min="75"
          max="150"
          step="5"
          :value="Math.round(size * 100)"
          @input="target.font_scale = +$event.target.value / 100"
        />
      </label>
      <button
        type="button"
        title="重置字号"
        :disabled="card ? !card.font_scale : size === 1"
        @click="card ? delete card.font_scale : (display.font_scale = 1)"
      >
        <RotateCcw />
      </button>
    </div>
    <template v-if="!card">
      <label
        >壁纸路径
        <input
          v-model="display.wallpaper"
          :disabled="uploading"
          placeholder="/var/lib/pulsar/wallpaper.jpg"
        />
      </label>
      <div v-if="upload" class="row">
        <input
          ref="file"
          style="display: none"
          type="file"
          accept="image/png,image/jpeg"
          @change="send"
        />
        <button type="button" :disabled="uploading" @click="file.click()">
          <Upload />{{ uploading ? '上传中…' : '上传壁纸' }}
        </button>
        <button
          v-if="display.wallpaper"
          type="button"
          :disabled="uploading"
          @click="display.wallpaper = ''"
        >
          清除
        </button>
      </div>
      <p v-if="error" role="alert">{{ error }}</p>
    </template>
  </section>
</template>
<style scoped>
.appearance {
  margin-bottom: 18px;
}
.heading {
  font-size: 12px;
  color: #aaa;
  margin: 15px 0 6px;
}
.swatches,
.presets,
.setting {
  display: flex;
  align-items: center;
  gap: 8px;
}
.swatches > div,
.setting label,
.presets button {
  flex: 1;
  min-width: 0;
}
.presets button {
  font-size: 12px;
  gap: 5px;
  padding: 8px 2px;
  border: 1px solid #343434;
}
.presets button[aria-pressed='true'] {
  border-color: #999;
}
i {
  width: 7px;
  height: 7px;
  border-radius: 50%;
}
.appearance input[type='range'] {
  padding: 0;
  accent-color: #eee;
  height: 18px;
}
.swatches button {
  width: 100%;
  padding: 4px;
}
.setting button {
  align-self: flex-end;
}
.appearance button svg {
  width: 14px;
  height: 14px;
}
span {
  float: right;
  font-variant-numeric: tabular-nums;
}
[role='alert'] {
  color: #ffc59b;
}
</style>
