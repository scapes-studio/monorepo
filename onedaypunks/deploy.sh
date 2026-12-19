#!/usr/bin/env bash
# Upload only the verified static documents, then health-check before switching.
set -euo pipefail
cd "$(dirname "$0")"
: "${DEPLOY_HOST:?Set DEPLOY_HOST to the SSH host}"
: "${EMBED_HOST:=punkscape.xyz}"
[[ $EMBED_HOST =~ ^[a-z0-9.-]+$ ]]
(cd dist && sha256sum --quiet -c ../manifest.sha256)
test "$(find dist -type f | wc -l)" = 10000
version=$(sha256sum manifest.sha256 nginx.conf | sha256sum | cut -c1-16)
target="root@$DEPLOY_HOST"
path="/srv/onedaypunks/$version"
if ! ssh -o BatchMode=yes "$target" "test -d $path"; then
  # Never overwrite files in a running container, even on a retry.
  staging="$path.upload-$$"
  ssh -o BatchMode=yes "$target" "mkdir -p /srv/onedaypunks && mkdir $staging"
  tar -czf - nginx.conf manifest.sha256 dist/onedaypunks |
    ssh -o BatchMode=yes "$target" "tar -xzf - -C $staging && mv -T $staging $path"
fi
ssh -o BatchMode=yes "$target" bash -s -- "$version" "$EMBED_HOST" <<'REMOTE'
set -euo pipefail
version=$1
host=$2
path="/srv/onedaypunks/$version"
name="onedaypunks-$version"
cd "$path/dist"
sha256sum --quiet -c ../manifest.sha256
test "$(cd .. && sha256sum manifest.sha256 nginx.conf | sha256sum | cut -c1-16)" = "$version"
if ! docker container inspect "$name" >/dev/null 2>&1; then
  docker run -d --name "$name" --restart unless-stopped --network kamal \
    --read-only --tmpfs /tmp:rw,noexec,nosuid,size=32m --user 101:101 \
    --security-opt no-new-privileges --cap-drop ALL --memory 96m --cpus 1 \
    -v "$path/dist:/srv:ro" -v "$path/nginx.conf:/etc/nginx/nginx.conf:ro" \
    nginx@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce \
    nginx -g 'daemon off;'
else
  docker start "$name"
fi
ip=$(docker inspect "$name" --format '{{.NetworkSettings.Networks.kamal.IPAddress}}')
for id in 0 3678 9999; do
  curl -fsS --retry 4 --retry-connrefused --max-time 5 "http://$ip:8080/onedaypunks/$id/embed" | cmp - "onedaypunks/$id/embed.html"
done
REMOTE

# Give each cache its own namespace so a release never reuses another's HTML.
config=$(sed "s/ORIGIN_NAME/onedaypunks-$version/g" cache.conf)
cache=$(echo "$config" | sha256sum | cut -c1-16)
echo "$config" | ssh -o BatchMode=yes "$target" "cat > $path/cache-$cache.tmp && mv $path/cache-$cache.tmp $path/cache-$cache.conf"
ssh -o BatchMode=yes "$target" bash -s -- "$version" "$EMBED_HOST" "$cache" <<'REMOTE'
set -euo pipefail
path="/srv/onedaypunks/$1"
host=$2
cache=$3
name="onedaypunks-cache-$cache"
test "$(sha256sum "$path/cache-$cache.conf" | cut -c1-16)" = "$cache"
if ! docker container inspect "$name" >/dev/null 2>&1; then
  install -d -o 101 -g 101 -m 750 "$path/cache-$cache"
  docker run -d --name "$name" --restart unless-stopped --network kamal \
    --read-only --tmpfs /tmp:rw,noexec,nosuid,size=32m --user 101:101 \
    --security-opt no-new-privileges --cap-drop ALL --memory 128m --cpus 1 \
    -v "$path/cache-$cache:/cache" -v "$path/cache-$cache.conf:/etc/nginx/nginx.conf:ro" \
    nginx@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce \
    nginx -g 'daemon off;'
else
  docker start "$name"
fi
ip=$(docker inspect "$name" --format '{{.NetworkSettings.Networks.kamal.IPAddress}}')
for id in 0 3678 9999; do
  curl -fsS --retry 4 --retry-connrefused --max-time 10 "http://$ip:8080/onedaypunks/$id/embed" | cmp - "$path/dist/onedaypunks/$id/embed.html"
done
# The root service owns TLS. Path services inherit its certificate.
docker exec kamal-proxy kamal-proxy deploy onedaypunks --host "$host" \
  --target "$name:8080" --path-prefix /onedaypunks --strip-path-prefix=false \
  --health-check-path /onedaypunks/3678/embed --health-check-interval 5s
docker exec kamal-proxy kamal-proxy list | grep onedaypunks
REMOTE
