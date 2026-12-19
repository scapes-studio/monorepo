#!/usr/bin/env bash
# Simulate Docker and Resend. No network or production credentials are used.
set -euo pipefail
cd "$(dirname "$0")"
STATE_DIRECTORY=$(mktemp -d)
export STATE_DIRECTORY ALERT_TO=test@1001.digital
export PATH="$STATE_DIRECTORY:$PATH"
cat > "$STATE_DIRECTORY/docker" <<'MOCK'
#!/usr/bin/env bash
set -eu
if [[ $1 == ps ]]; then echo mock; exit; fi
[[ $1 == exec && $3 == mock ]]
{
  cat <<'NODE'
import assert from 'node:assert/strict'
import { appendFileSync } from 'node:fs'
globalThis.fetch = async (url, opts) => {
  assert.equal(url, 'https://api.resend.com/emails')
  assert.equal(opts.headers.authorization, 'Bearer synthetic')
  assert.deepEqual(JSON.parse(opts.body).to, ['test@1001.digital'])
  const key = opts.headers['idempotency-key']
  assert.match(key, /^onedaypunks\/\d+$/)
  appendFileSync(process.env.STATE_DIRECTORY + '/attempts', key + '\n')
  return { ok: !process.env.FAIL_SEND, status: 503 }
}
NODE
  cat
} | BOOKING_RESEND_API_KEY=synthetic node "${@:5}"
MOCK
chmod +x "$STATE_DIRECTORY/docker"
export SERVICE_RESULT=exit-code
if FAIL_SEND=1 ./notify.sh 2>"$STATE_DIRECTORY/error"; then exit 1; fi
grep -q 'Resend returned HTTP 503' "$STATE_DIRECTORY/error"
./notify.sh
./notify.sh
test "$(wc -l < "$STATE_DIRECTORY/attempts")" = 2
test "$(sort -u "$STATE_DIRECTORY/attempts" | wc -l)" = 1
SERVICE_RESULT=success ./notify.sh
test ! -e "$STATE_DIRECTORY/incident"
./notify.sh
test "$(wc -l < "$STATE_DIRECTORY/attempts")" = 3
test "$(sort -u "$STATE_DIRECTORY/attempts" | wc -l)" = 2
SERVICE_RESULT=success ./notify.sh
for file in docker attempts error; do unlink "$STATE_DIRECTORY/$file"; done
rmdir "$STATE_DIRECTORY"
echo 'Verified retry, deduplication and recovery with a mock sender'
