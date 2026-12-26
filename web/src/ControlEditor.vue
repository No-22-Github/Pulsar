<script setup>
import { computed } from 'vue'
const props = defineProps({ card: Object, source: Object, row: Object, locked: Boolean, shared: Boolean })
const emit = defineEmits(['send', 'refresh'])
const service = computed(() => props.card.type === 'service')
const verbs = computed(() =>
  service.value
    ? [
        ['start', '启动'],
        ['stop', '停止'],
        ['restart', '重启'],
      ]
    : [
        ['on', '开启'],
        ['off', '关闭'],
      ],
)
function send(verb, title) {
  if (service.value && !window.confirm('确认' + title + ' ' + props.source.url.slice(10) + '？')) return
  emit('send', verb)
}
</script>
<template>
  <label
    >{{ service ? '服务地址' : '状态接口 GET'
    }}<input
      v-model.trim="source.url"
      :readonly="shared"
      :placeholder="service ? 'systemd://example.service' : 'https://example.org/state'"
  /></label>
  <small v-if="shared">地址由多张卡片共享，请在数据源中修改。</small>
  <label
    >状态刷新间隔（秒）<input
      type="number"
      min="1"
      max="86400"
      v-model.number="source.interval"
      :readonly="shared"
  /></label>
  <template v-if="!service">
    <label>状态字段<input v-model.trim="card.path" placeholder="data.enabled" /></label>
    <div class="pair">
      <label>开启值<input v-model="card.on_value" placeholder="true" /></label>
      <label>关闭值<input v-model="card.off_value" placeholder="false" /></label>
    </div>
    <section v-for="[side, label] in verbs" :key="side" class="command">
      <label
        >{{ label }}地址<input v-model.trim="card[side + '_url']" placeholder="https://example.org/power"
      /></label>
      <label
        >{{ label }}方法<select
          v-model="card[side + '_method']"
          @change="card[side + '_method'] === 'GET' && delete card[side + '_body']"
        >
          <option v-for="method in ['POST', 'PUT', 'PATCH', 'DELETE', 'GET']" :key="method">
            {{ method }}
          </option>
        </select></label
      >
      <label v-if="card[side + '_method'] !== 'GET'"
        >{{ label }}请求体（可选 JSON）<textarea
          v-model="card[side + '_body']"
          :placeholder="JSON.stringify({ enabled: side === 'on' })"
        />
      </label>
    </section>
    <p>请求由手机发送。点按手机卡片直接切换，执行后重新读取状态。请勿在地址中放入密钥。</p>
  </template>
  <p v-else>由设备上的 systemctl 执行。普通用户需授权该服务，root 模式需配置允许列表。</p>
  <div class="command">
    <div class="row">
      <b>实际状态</b><span>{{ row?.pending ? '执行中…' : (row?.text ?? '—') }}</span>
      <button class="ml-auto" :disabled="locked || row?.pending" @click="emit('refresh')">刷新</button>
    </div>
    <small v-if="row?.error || row?.actionError" class="text-amber-300">{{
      row.actionError || row.error
    }}</small>
    <small v-if="locked">配置同步后可操作</small>
    <div class="row">
      <button
        v-for="[verb, title] in verbs"
        :key="verb"
        class="active flex-1"
        :disabled="
          locked ||
          row?.pending ||
          (!service && (row?.on == null || row?.error || row.on === (verb === 'on')))
        "
        @click="send(verb, title)"
      >
        {{ title }}
      </button>
    </div>
  </div>
</template>
<style scoped>
.command {
  border-top: 1px solid #ffffff18;
  margin: 16px 0;
  padding-top: 4px;
}
.command textarea {
  min-height: 62px;
  font: 12px/1.4 monospace;
}
</style>
