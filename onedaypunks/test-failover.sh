#!/usr/bin/env bash
# Test with the production replica over verified HTTPS. No live service is stopped.
set -Eeuo pipefail
cd "$(dirname "$0")"
network="odp-failover-$$"
tmp=$(mktemp -d)
image=nginx@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce
cleanup() {
  docker rm -f "$network-cache" "$network-art" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null
}
docker network create "$network" >/dev/null
trap cleanup EXIT
sed -e "s/ORIGIN_NAME/$network-art/" -e 's/valid 200 7d/valid 200 1s/' cache.conf > "$tmp/nginx.conf"
chmod 644 "$tmp/nginx.conf"
docker run -d --name "$network-art" --network "$network" --read-only --tmpfs /tmp \
  --user 101:101 -v "$PWD/dist:/srv:ro" -v "$PWD/nginx.conf:/etc/nginx/nginx.conf:ro" \
  "$image" nginx -g 'daemon off;' >/dev/null
docker run -d --name "$network-cache" --network "$network" -p 127.0.0.1::8080 --read-only \
  --tmpfs /tmp --tmpfs /cache --user 101:101 -v "$tmp/nginx.conf:/etc/nginx/nginx.conf:ro" \
  "$image" nginx -g 'daemon off;' >/dev/null
port=$(docker port "$network-cache" 8080/tcp)
check() {
  curl -fsS --max-time 10 --retry 2 --retry-connrefused -D "$tmp/headers" \
    "http://$port/onedaypunks/$1/embed" | cmp - "dist/onedaypunks/$1/embed.html"
  grep -i "^X-Embed-Source: $2" "$tmp/headers"
  grep -i "^X-Embed-Cache: $3" "$tmp/headers"
}
trap 'docker logs "$network-cache" >&2' ERR
check 3678 origin MISS
check 3678 origin HIT
docker stop "$network-art" >/dev/null
check 9999 replica MISS
sleep 3
check 3678 origin STALE
echo 'Live CDN replica, cache hit, and expired cache serving verified'
