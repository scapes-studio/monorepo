// Matching static pages are served directly at the edge. Leave all other
// requests, including the legacy token-page redirect, to the existing host.
export default {
  fetch(request) {
    return fetch(request)
  },
}
