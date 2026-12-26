<script setup>
import { computed, useId } from 'vue'
import { plotData } from './chart.mjs'
const props = defineProps({ card: Object, row: Object })
const gradient = useId()
const plot = computed(() => plotData(props.row.points, props.card.plot))
const line = computed(() => plot.value.points.map(p => p.x*300 + ',' + p.y*100).join(' '))
const docker = computed(() => props.card.type === 'plugin:docker')
</script>
<template>
  <div class="plugin">
    <header><span class="truncate">{{ card.title }}</span>
      <strong v-if="docker">{{ row.total == null ? '—' : row.running+' / '+row.total }}</strong>
      <strong v-else>{{ row.text == null ? '—' : row.text+' '+(card.unit || '') }}</strong>
    </header>
    <template v-if="docker">
      <div class="track"><div :style="{width:(row.total ? 100*row.running/row.total : 0)+'%'}"/></div>
      <div v-if="!row.error && !row.containers?.length && row.version" class="engine">
        <span>引擎<b>{{row.version}}</b></span><span>本地镜像<b>{{row.images}}</b></span><span class="ram">存储<b>{{row.storage}}</b></span>
      </div>
      <small v-else-if="row.error || !row.containers?.length">{{ row.error || (row.total===0?'暂无容器':'保存后连接 Docker') }}</small>
      <div v-else class="items">
        <div v-for="r in row.containers" :key="r.name">
          <i :class="{on:r.state==='running'}"/><span class="truncate">{{r.name}}</span>
          {{r.cpu || r.state}} <span class="ram">{{r.memory}}</span>
        </div>
      </div>
    </template>
    <template v-else>
      <small v-if="!line">{{row.error || '等待采样'}}</small>
      <svg v-else viewBox="0 0 300 100" preserveAspectRatio="none">
        <defs><linearGradient :id="gradient" x1="0" y1="0" x2="0" y2="1">
          <stop stop-color="currentColor" stop-opacity=".4"/><stop offset="1" stop-color="currentColor" stop-opacity=".025"/>
        </linearGradient></defs>
        <path d="M0 5H300 M0 50H300 M0 95H300" stroke="currentColor" opacity=".14"/>
        <template v-if="card.plot==='bar'">
          <rect v-for="(p,i) in plot.points" :key="i" :x="p.x*300-108/plot.points.length" :width="216/plot.points.length" :y="Math.min(p.y,plot.zero)*100" :height="Math.max(1,Math.abs(p.y-plot.zero)*100)" fill="currentColor"/>
        </template>
        <circle v-else-if="plot.points.length===1" cx="150" cy="50" r="3" fill="currentColor"/>
        <template v-else>
          <polygon v-if="card.plot!=='line'" :points="'0,100 '+line+' 300,100'" :fill="'url(#'+gradient+')'"/>
          <polyline :points="line" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" vector-effect="non-scaling-stroke"/>
        </template>
      </svg>
      <footer>最低　{{plot.low}}　　 最高　{{plot.high}}</footer>
    </template>
  </div>
</template>
<style scoped>
.plugin { position:absolute; inset:min(13px,8cqh); display:flex; flex-direction:column; gap:5px; font-size:calc(13px * var(--scale)); overflow:hidden; }
.engine {display:flex;align-items:center;flex:1}
.engine span {flex:1;color:var(--muted)}
.engine b {display:block;color:var(--service-ink);font-size:15px}
header,.items div { display:flex; align-items:center; gap:6px }
strong { margin-left:auto; font-size:clamp(14px,14cqh,24px); white-space:nowrap }
strong,svg {color:var(--accent)}
svg,.items {flex:1;min-height:0;width:100%;overflow:hidden}
footer,small,.ram {color:var(--muted);font-size:11px}
small {margin:auto}
.track,.track div {background:#ffffff18;height:4px;border-radius:2px}
.track div,i.on {background:var(--accent)}
i {background:var(--muted);width:7px;height:7px;border-radius:50%}
.items div {height:24px}
.items .truncate {flex:1}
@container (height < 100px) {footer {display:none}}
@container (width < 240px) {.ram {display:none}}
</style>
