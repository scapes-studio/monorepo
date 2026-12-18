<template>
  <div class="onedaypunk-embed">
    <img
      v-if="imageUrl"
      :src="imageUrl"
      :alt="title"
    />
  </div>
</template>

<script setup lang="ts">
definePageMeta({
  layout: 'embed',
  validate: route => /^(0|[1-9]\d{0,3})$/.test(String(route.params.id)),
})

const route = useRoute()
const { resolveIpfsUrl } = useIpfs()

// Each token directory contains the original PNG alongside metadata.json.
const COLLECTION_CID = 'QmVtbahSw69pScLgwGUMTnVPR6FkVMeH5ntQimkn5bSD6y'

const title = computed(() => `One Day I'll Be A Punk #${route.params.id}`)
const imageUrl = computed(() =>
  resolveIpfsUrl(`ipfs://${COLLECTION_CID}/${route.params.id}/image.png`),
)

useHead({ title })
</script>

<style scoped>
.onedaypunk-embed {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 100vw;
  height: 100dvh;
}

.onedaypunk-embed img {
  max-width: 100%;
  max-height: 100%;
  image-rendering: pixelated;
}
</style>
