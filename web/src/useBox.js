import { computed, ref, onMounted, onUnmounted } from 'vue'

export function useBox(layout) {
  const el = ref(null)
  const dimensions = ref([140, 140])
  const plan = computed(() => layout(...dimensions.value))
  const observer = new ResizeObserver(([entry]) => {
    dimensions.value = [entry.contentRect.width, entry.contentRect.height]
  })
  onMounted(() => observer.observe(el.value))
  onUnmounted(() => observer.disconnect())
  return { el, plan }
}
