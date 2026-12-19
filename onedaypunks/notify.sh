#!/usr/bin/env bash
# systemd runs this on the host. The untrusted browser never sees mail settings.
set -euo pipefail
state="${STATE_DIRECTORY:?}/incident"
if [[ ${SERVICE_RESULT:?} == success ]]; then
  if [[ -f $state ]]; then unlink "$state"; fi
  exit 0
fi
if [[ -z ${ALERT_TO:-} || ${SERVICE_RESULT} == start-limit-hit ]]; then exit 0; fi

# Retry a failed notification with the same idempotency key on the next run.
if [[ ! -s $state ]]; then date +%s%N > "$state"; fi
incident=$(cat "$state")
if [[ $incident == sent ]]; then exit 0; fi
[[ $incident =~ ^[0-9]+$ ]]

# Use the existing company sender in place. Never copy its key to the host.
web=$(docker ps --filter 'name=^/1001-website-web-' --format '{{.ID}}' | head -n 1)
: "${web:?1001.digital sender is unavailable}"
docker exec -i "$web" node --input-type=module - "$ALERT_TO" "$incident" <<'NODE'
const [, , to, incident] = process.argv
const key = process.env.BOOKING_RESEND_API_KEY
const from = process.env.BOOKING_NOTIFICATION_FROM || 'OneDayPunk monitor <bookings@1001.digital>'
if (!key || !/@1001\.digital>?$/.test(from)) throw new Error('Check the 1001.digital sender')
const response = await fetch('https://api.resend.com/emails', {
  method: 'POST',
  redirect: 'error',
  signal: AbortSignal.timeout(10_000),
  headers: {
    authorization: `Bearer ${key}`,
    'content-type': 'application/json',
    'idempotency-key': `onedaypunks/${incident}`,
  },
  body: JSON.stringify({
    from, to: [to], subject: 'OneDayPunk availability check failed',
    text: [
      'The 1001.digital browser monitor could not verify all OneDayPunk checks.',
      'Check https://punkscape.xyz/onedaypunks/3678/embed and both IPFS copies.',
      'For the failed URL and error, run journalctl -u onedaypunks-monitor.service on the 1001.digital host.',
      'The monitor checks again every five minutes. It will alert again after recovery if another incident starts.',
    ].join('\n\n'),
  }),
})
if (!response.ok) throw new Error(`Resend returned HTTP ${response.status}`)
NODE
echo sent > "$state"
echo 'OneDayPunk incident email accepted by Resend'
