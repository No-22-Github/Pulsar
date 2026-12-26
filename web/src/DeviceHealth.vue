<script setup>
import { computed } from 'vue'
const props = defineProps({ display: { type: Object, required: true }, values: Object })
const info = computed(
  () =>
    Object.entries(props.values || {}).find(([name, source]) => name.startsWith('@') && source?.info)?.[1]
      .info || {},
)
const fields = [
  ['ambientLux', '环境光', ' lx', 0],
  ['brightness', '当前亮度', '%', 0],
  ['cpuTemp', 'CPU 最高温度', ' °C', 1],
  ['gpuTemp', 'GPU 最高温度', ' °C', 1],
  ['battery', '电量', '%', 0],
  ['batteryNote', '电池状态'],
  ['batteryVoltage', '电池电压', ' V', 3],
  ['batteryCurrent', '电池电流', ' mA', 1],
  ['batteryPower', '电池端功率', ' W', 3],
  ['pmicTemp', '充电芯片温度', ' °C', 1],
  ['batteryTemp', '电池温度', ' °C', 1],
  ['batteryHealth', '驱动报告状态'],
  ['batteryCapacityRatio', '满充 / 设计容量', '%', 1],
  ['batteryCycles', '循环次数', '', 0],
]
const rows = computed(() =>
  fields
    .filter(([key]) => info.value[key] != null)
    .map(([key, name, unit, precision]) => {
      const value = info.value[key]
      return { key, name, value: typeof value === 'number' ? value.toFixed(precision) + unit : value }
    }),
)
</script>
<template>
  <section class="health">
    <b>环境光与设备状态</b>
    <label class="row"><input type="checkbox" v-model="display.auto_brightness" />自动亮度</label>
    <template v-if="display.auto_brightness">
      <label
        >最低亮度 <output>{{ display.brightness_min ?? 8 }}%</output>
        <input
          type="range"
          min="1"
          :max="display.brightness_max ?? 75"
          :value="display.brightness_min ?? 8"
          @input="display.brightness_min = +$event.target.value"
        />
      </label>
      <label
        >最高亮度 <output>{{ display.brightness_max ?? 75 }}%</output>
        <input
          type="range"
          :min="display.brightness_min ?? 8"
          max="100"
          :value="display.brightness_max ?? 75"
          @input="display.brightness_max = +$event.target.value"
        />
      </label>
      <p>
        仅在独立看板模式下生效。手动调整后暂停自动调节 30 秒。{{
          info.ambientLux == null ? '暂未收到照度数据，保持当前亮度。' : ''
        }}
      </p>
    </template>
    <label v-if="display.oled_shift"
      >OLED 微移幅度 <output>{{ display.shift_pixels ?? 1 }} px</output>
      <input
        type="range"
        min="1"
        max="4"
        :value="display.shift_pixels ?? 1"
        @input="display.shift_pixels = +$event.target.value"
      />
    </label>
    <dl v-if="rows.length">
      <template v-for="r in rows" :key="r.key"
        ><dt :title="r.key">{{ r.name }}</dt>
        <dd>{{ r.value }}</dd></template
      >
    </dl>
    <p v-else>等待本机系统数据源。</p>
    <p v-if="info.batteryEstimated">电量由电压估算，充电芯片温度不代表电芯温度。</p>
  </section>
</template>
<style scoped>
.health {
  margin: 18px 0;
}
.health input[type='range'] {
  padding: 0;
  accent-color: #eee;
}
.health label.row {
  display: flex;
}
output {
  float: right;
}
dl {
  display: grid;
  grid-template-columns: 1fr auto;
  gap: 6px 12px;
  font-size: 12px;
  margin: 16px 0 8px;
  color: #aaa;
}
dd {
  text-align: right;
  color: #eee;
  font-variant-numeric: tabular-nums;
}
p {
  line-height: 1.5;
  margin-top: 8px;
}
</style>
