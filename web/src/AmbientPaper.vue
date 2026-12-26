<script setup>
import { onMounted, onUnmounted, ref, watch } from 'vue'
import source from '../../shaders/ambient.frag?raw'

const props = defineProps({ mode: String, fps: Number, aspect: Number, device: Object })
const canvas = ref(null)
const fallback = ref(false)
let gl, program, timer, phase, variant, aspect
// Share the Qt shader body. WebGL uses individual uniforms and a top-left UV origin.
function shader(type, text) {
  const unit = gl.createShader(type)
  gl.shaderSource(unit, '#version 300 es\nprecision highp float;\n' + text)
  gl.compileShader(unit)
  gl.attachShader(program, unit)
  gl.deleteShader(unit)
}
function init() {
  gl = canvas.value.getContext('webgl2', { alpha: false, antialias: false })
  if (!gl) return false
  program = gl.createProgram()
  shader(
    gl.VERTEX_SHADER,
    `out vec2 qt_TexCoord0;
  void main(){
    vec2 p=vec2(gl_VertexID==1?2.:0.,gl_VertexID==2?2.:0.);
    qt_TexCoord0=vec2(p.x,1.-p.y);
    gl_Position=vec4(p*2.-1.,0.,1.);
  }`,
  )
  shader(
    gl.FRAGMENT_SHADER,
    `in vec2 qt_TexCoord0;
    out vec4 color;
    uniform float phase,variant,aspect;
    const float qt_Opacity=1.;
  ` + source.slice(source.indexOf('void main()')).replaceAll('ub.', ''),
  )
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return false
  gl.useProgram(program)
  phase = gl.getUniformLocation(program, 'phase')
  variant = gl.getUniformLocation(program, 'variant')
  aspect = gl.getUniformLocation(program, 'aspect')
  return true
}
// Keep draft motion continuous while the phone is dimmed or has no effect enabled.
let anchor
function draw() {
  clearTimeout(timer)
  if (document.hidden || fallback.value || !gl || gl.isContextLost()) return
  const { device } = props
  if (device.phase != null && anchor?.phase !== device.phase) anchor = device
  const t = (anchor?.phase ?? 0) + ((performance.now() - (anchor?.received ?? 0)) * Math.PI) / 18000
  gl.viewport(0, 0, canvas.value.width, canvas.value.height)
  gl.uniform1f(phase, t)
  gl.uniform1f(variant, ['off', 'aurora', 'dusk', 'tide'].indexOf(props.mode))
  gl.uniform1f(aspect, props.aspect)
  gl.drawArrays(gl.TRIANGLES, 0, 3)
  timer = setTimeout(draw, Math.round(1000 / (props.fps || 10)))
}
function start() {
  fallback.value = !init()
  draw()
}
watch(() => [props.aspect, props.mode, props.fps], draw, { flush: 'post' })
onMounted(() => {
  start()
  document.addEventListener('visibilitychange', draw)
})
onUnmounted(() => {
  clearTimeout(timer)
  document.removeEventListener('visibilitychange', draw)
  if (program) gl.deleteProgram(program)
})
</script>
<template>
  <canvas
    ref="canvas"
    :width="aspect > 1 ? 384 : 216"
    :height="aspect > 1 ? 216 : 384"
    @webglcontextlost.prevent="fallback = true"
    @webglcontextrestored="start"
    :data-renderer="fallback ? 'gradient' : 'webgl2'"
    aria-hidden="true"
  />
</template>
<style scoped>
canvas {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  pointer-events: none;
}
canvas[data-renderer='gradient'] {
  background: inherit;
  background-size: 150% 150%;
  animation: drift 18s ease-in-out infinite alternate;
}
@keyframes drift {
  to {
    background-position: 100% 100%;
  }
}
</style>
