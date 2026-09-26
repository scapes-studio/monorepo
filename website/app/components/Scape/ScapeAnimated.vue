<template>
  <div
    class="scape-animated-image"
    :class="{ 'scape-animated-image--play': play }"
  >
    <ScapeImage
      :id="id"
      :scape-count="scapeCount"
      @loaded="handleScapeLoaded"
    />
    <div
      v-if="play"
      class="scape-animated-image__iframe"
    >
      <iframe
        :src="embedUrl"
        frameborder="0"
      ></iframe>
    </div>
  </div>
  <div class="scape-animated-controls">
    <ScapeDownload :token-id="String(id)" />
    <Button
      v-if="isPlayable && scapeImageLoaded"
      type="button"
      class="small"
      :aria-label="playbackLabel"
      :title="playbackLabel"
      @click="togglePlay"
    >
      <IconPause
        v-if="play"
        aria-hidden="true"
      />
      <IconPlay
        v-else
        aria-hidden="true"
      />
    </Button>
  </div>
</template>

<script setup lang="ts">
import type { PropType } from 'vue'

const props = defineProps({
  id: {
    type: [String, Number, BigInt] as PropType<string | number | bigint>,
    required: true,
  },
  scapeCount: {
    type: Number,
    default: 1,
  },
})

const isPlayable = computed(() => Number(props.id) <= 10000)
const play = ref(false)
const scapeImageLoaded = ref(false)
const playbackLabel = computed(
  () => play.value ? 'Pause animation' : 'Play animation',
)
const embedUrl = computed(
  () =>
    `https://embed.scapes.xyz/?simple&autoplay&chapter-switch=false&sound-control=false#${props.id}`,
)

const handleScapeLoaded = () => {
  scapeImageLoaded.value = true
}

const togglePlay = () => {
  if (!scapeImageLoaded.value) return
  play.value = !play.value
}

watch(
  () => props.id,
  () => {
    play.value = false
    scapeImageLoaded.value = false
  },
)
</script>

<style scoped>
.scape-animated-image {
  position: relative;
  width: 100%;
  display: grid;
  place-items: center;
  container-type: inline-size;
}

.scape-animated-image__iframe,
.scape-animated-image__iframe iframe {
  position: absolute;
  width: 100%;
  height: 100%;
  top: 0;
  left: 0;
}

.scape-animated-image__iframe {
  opacity: 0;
  pointer-events: none;
  overflow: hidden;
  border-radius: var(--border-radius-sm);
  transition: opacity var(--speed-slow);
  z-index: 5;
}

.scape-animated-image__iframe iframe {
  border: 0;
}

.scape-animated-controls {
  position: absolute;
  right: 0;
  top: 0;
  z-index: 6;
  display: flex;
  gap: var(--grid-gutter);
}

.scape-animated-controls :deep(button.small) {
  width: calc(var(--scape-height) / 2);
  height: calc(var(--scape-height) / 2);
  padding: 0;
  box-shadow: none;
  background: var(--gray-z-1);

  & > svg {
    width: calc(var(--scape-height) / 4);
    height: calc(var(--scape-height) / 4);
    color: var(--gray-z-5);
    --border-color: var(--gray-z-5);
  }
}

.scape-animated-image--play .scape-animated-image__iframe {
  opacity: 1;
  pointer-events: auto;
}
</style>
