#!/usr/bin/env bash
# Only the standalone browser check and its public checksums enter the image.
set -euo pipefail
cd "$(dirname "$0")"
: "${MONITOR_HOST:?Set MONITOR_HOST to the independent SSH host}"
remote="root@$MONITOR_HOST"
if [[ -n ${ALERT_TO:-} ]]; then
  [[ $ALERT_TO =~ ^[a-zA-Z0-9._+-]+@1001\.digital$ ]]
fi

tar cf - monitor.Dockerfile check.cjs manifest.sha256 |
  ssh -o BatchMode=yes "$remote" 'docker build -t onedaypunks-monitor:candidate -f monitor.Dockerfile -'

ssh -o BatchMode=yes "$remote" 'docker run --init --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,nodev,size=128m --cap-drop=ALL --security-opt=no-new-privileges --pids-limit=160 --memory=512m --cpus=1 onedaypunks-monitor:candidate node check.cjs'

if [[ -n ${ALERT_TO:-} ]]; then
  printf 'ALERT_TO=%s\n' "$ALERT_TO" |
    ssh -o BatchMode=yes "$remote" 'umask 077; cat > /etc/onedaypunks-monitor.env'
fi

tar cf - notify.sh onedaypunks-monitor.{service,timer} |
  ssh -o BatchMode=yes "$remote" 'set -eu
    stage=$(mktemp -d)
    cd "$stage"
    tar xf -
    bash -n notify.sh
    install -D -m 755 notify.sh /usr/local/lib/onedaypunks-monitor/notify.sh
    systemd-analyze verify onedaypunks-monitor.service onedaypunks-monitor.timer
    docker tag onedaypunks-monitor:candidate onedaypunks-monitor:current
    install -m 644 onedaypunks-monitor.service onedaypunks-monitor.timer /etc/systemd/system/
    systemctl daemon-reload
    systemctl enable --now onedaypunks-monitor.timer
    systemctl list-timers onedaypunks-monitor.timer
    unlink notify.sh
    unlink onedaypunks-monitor.service
    unlink onedaypunks-monitor.timer
    rmdir "$stage"'
