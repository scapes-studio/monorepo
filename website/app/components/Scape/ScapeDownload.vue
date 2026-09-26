<template>
  <Button
    type="button"
    class="small"
    :aria-label="label"
    :aria-busy="downloading"
    :title="label"
    :disabled="downloading"
    @click="download"
  >
    <svg
      viewBox="0 0 24 24"
      fill="currentColor"
      aria-hidden="true"
      :class="{ 'scape-download__spinner': downloading }"
    >
      <path
        v-if="downloading"
        d="M12 3a9 9 0 1 1-9 9"
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
      />
      <path
        v-else
        d="M9 3h6v6h4l-7 7-7-7h4zM5 18h14v3H5z"
      />
    </svg>
  </Button>
  <p
    v-if="error"
    class="scape-download__error"
    role="alert"
  >
    {{ error }}
  </p>
</template>

<script setup lang="ts">
const props = defineProps<{ tokenId: string }>()

const downloading = ref(false)
const error = ref<string | null>(null)
const label = computed(() => downloading.value ? 'Downloading PNG…' : 'Download PNG')
let request: AbortController | null = null

const download = async () => {
  if (downloading.value) return

  const tokenId = props.tokenId
  const controller = new AbortController()
  request = controller
  downloading.value = true
  error.value = null

  try {
    const response = await fetch(
      `https://cdn.scapes.xyz/scapes/lg/${tokenId}.png`,
      { signal: controller.signal },
    )
    if (!response.ok) {
      throw new Error(`Image request failed (${response.status})`)
    }

    const blob = await response.blob()
    if (!blob.size || blob.type !== 'image/png') {
      throw new Error('Image response was not a PNG')
    }
    if (controller.signal.aborted) return

    const url = URL.createObjectURL(blob)
    const link = document.createElement('a')
    link.href = url
    link.download = `scape-${tokenId}.png`
    link.hidden = true
    document.body.append(link)

    try {
      link.click()
    } finally {
      link.remove()
      // Allow the browser to begin saving before releasing the blob.
      setTimeout(() => URL.revokeObjectURL(url), 1000)
    }
  } catch (cause) {
    if (controller.signal.aborted) return
    console.error(`Failed to download Scape #${tokenId}:`, cause)
    error.value = 'Could not download PNG. Please try again.'
  } finally {
    if (request === controller) {
      request = null
      downloading.value = false
    }
  }
}

const reset = () => {
  request?.abort()
  request = null
  downloading.value = false
  error.value = null
}

watch(() => props.tokenId, reset)
onBeforeUnmount(reset)
</script>

<style scoped>
.scape-download__spinner {
  animation: scape-download-spin var(--speed-slow) linear infinite;
}

.scape-download__error {
  position: absolute;
  top: calc(var(--scape-height) / 2 + var(--grid-gutter));
  right: 0;
  width: max-content;
  max-width: calc(var(--scape-width) * 2);
  margin: 0;
  padding: var(--spacer-sm);
  background: var(--background);
  color: var(--muted);
  font-size: var(--font-sm);
}

@keyframes scape-download-spin {
  to {
    transform: rotate(360deg);
  }
}

@media (prefers-reduced-motion: reduce) {
  .scape-download__spinner {
    animation: none;
  }
}
</style>
