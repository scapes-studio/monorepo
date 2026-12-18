#!/usr/bin/env bash
# Test the production proxy version and overlapping routes on an isolated network.
set -euo pipefail
cd "$(dirname "$0")"
network="odp-test-$$"
cleanup() {
  docker rm -f "$network-proxy" "$network-art" "$network-site" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null
}
docker network create "$network" >/dev/null
trap cleanup EXIT
nginx=nginx@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce
docker run -d --name "$network-site" --network "$network" "$nginx" >/dev/null
docker run -d --name "$network-art" --network "$network" --read-only --tmpfs /tmp \
  --user 101:101 -v "$PWD/dist:/srv:ro" -v "$PWD/nginx.conf:/etc/nginx/nginx.conf:ro" \
  "$nginx" nginx -g 'daemon off;' >/dev/null
docker run -d --name "$network-proxy" --network "$network" -p 127.0.0.1::80 basecamp/kamal-proxy:v0.9.0 >/dev/null
port=$(docker port "$network-proxy" 80/tcp)
proxy() { docker exec "$network-proxy" kamal-proxy "$@"; }
request() { curl -sS -H 'Host: punkscape.test' "http://$port$1" "${@:2}"; }
proxy deploy site --host scapes.test --host punkscape.test --target "$network-site:80" --health-check-path /
proxy deploy embeds --host punkscape.test --target "$network-art:8080" --health-check-path /onedaypunks/3678/embed \
  --path-prefix /onedaypunks --strip-path-prefix=false
proxy list
request / | grep -q 'Welcome to nginx'
test "$(request /onedaypunks/3678 -o /dev/null -w '%{http_code}')" = 301
test "$(request /onedaypunks/10000/embed -o /dev/null -w '%{http_code}')" = 404
for id in 0 3678 9999; do
  request "/onedaypunks/$id/embed" --compressed | cmp - "dist/onedaypunks/$id/embed.html"
done
docker stop "$network-site" >/dev/null
request /onedaypunks/3678/embed | cmp - dist/onedaypunks/3678/embed.html
docker start "$network-site" >/dev/null
proxy remove embeds
request / | grep -q 'Welcome to nginx'
echo 'Routing, independent serving and rollback verified'
