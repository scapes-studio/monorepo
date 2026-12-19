#!/usr/bin/env bash
# Keep edge-only headers outside the files deployed to the origins.
set -euo pipefail
cd "$(dirname "$0")"
(cd dist && sha256sum --quiet -c ../manifest.sha256)
test "$(find dist -type f | wc -l)" = 10000
trap 'unlink dist/_headers' EXIT
cp _headers dist/_headers
wrangler deploy "$@"
