# Scapes Studio

Monorepo for the [Scapes](https://scapes.xyz) ecosystem — an onchain indexer and website tracking PunkScapes, Scapes, and TwentySevenYearScapes NFT collections.

## Architecture

- **`indexer/`** — [Ponder](https://ponder.sh) indexer with Hono API, Drizzle ORM, and PostgreSQL.
- **`website/`** — [Nuxt 4](https://nuxt.com) (Vue 3) frontend.
- **`abis/`** — Shared contract ABIs.

## Prerequisites

- Node.js >= 18.14
- [pnpm](https://pnpm.io)
- Docker (for the dev database)

## Setup

```sh
pnpm install
```

### Environment variables

Copy the example env files and fill in your values:

```sh
# Indexer — needs at minimum an Ethereum RPC URL and database connection
cp indexer/.env.local.example indexer/.env.local

# Website
cp website/.env.example website/.env
```

Required indexer variables:
- `PONDER_RPC_URL_1` — Ethereum RPC endpoint
- `DATABASE_URL` — PostgreSQL connection string (default: `postgresql://ponder:ponder@localhost:5433/ponder`)

### Database

Start a local PostgreSQL instance:

```sh
docker compose -f indexer/docker-compose.yml up -d
```

## Development

```sh
# Run the indexer (hot reload)
pnpm dev

# Run the website (port 3311)
pnpm --filter @scapes-studio/website dev
```

### API endpoints

- `GET/POST /graphql` — GraphQL API
- `GET /sql/*` — SQL over HTTP
- `GET /profiles/:address` — ENS profile
- `GET /seaport/sales/:slug` — Sales by collection
- `GET /seaport/stats/volume/:slug` — Volume stats
- `GET /scapes/:tokenId/history` — Transfer history with sales

## Verification

```sh
# Typecheck all packages
pnpm typecheck

# Lint the indexer
pnpm --filter @scapes-studio/indexer lint
```

## Deployment

Both packages deploy via [Kamal](https://kamal-deploy.org). Deployment config lives in `indexer/config/deploy.yml` and `website/config/deploy.yml`, and reads infrastructure details from environment variables.

```sh
# Indexer
pnpm --filter @scapes-studio/indexer kamal:deploy

# Website
pnpm --filter @scapes-studio/website kamal:deploy
```

### OneDayPunk embeds

The original `https://punkscape.xyz/onedaypunks/{id}/embed` URLs serve static
documents independently of Nuxt and IPFS. Each contains the original PNG.
Kamal Proxy routes only `/onedaypunks` on this host to the standalone service.
The website's root service owns the TLS settings and handles all other paths.

Run from the repository root with Python 3 and Kubo installed.

```sh
python3 onedaypunks/build.py
(cd onedaypunks/dist && sha256sum --quiet -c ../manifest.sha256)
onedaypunks/test-proxy.sh     # Docker routing and rollback
onedaypunks/test-failover.sh  # Local origin outage and live replica
onedaypunks/test-notify.sh    # Mock email failures and recovery
DEPLOY_HOST="$SCAPES_HOST" onedaypunks/deploy.sh
```

The build checks the archive checksum, restores into a temporary offline
IPFS repository and verifies all 10,000 HTML hashes. The release includes
only those pages. Deploying a previous version uses the same commands from
that commit. Removing the path service with
`docker exec kamal-proxy kamal-proxy remove onedaypunks` on the host returns
the route to the website and its IPFS dependency.

GitHub Pages rebuilds [the independent replica](https://scapes-studio.github.io/monorepo/onedaypunks/3678/embed.html)
from the same archive on changes to the archive, generator or manifest.
The front cache serves a verified local release, keeps stale documents on
origin failures and fetches cold misses from the replica over HTTPS if the
local origin is unavailable. Each release has its own cache directory.
Check the `X-Embed-Cache` and `X-Embed-Source` headers when diagnosing misses.
The cache and local origin run on the Scapes host. GitHub Pages and
[Cloudflare](https://1001.digital/onedaypunks/3678/embed) remain available
separately if that entire host is down.

Run `onedaypunks/publish-edge.sh` after building, with Wrangler authenticated
to the 1001.digital account. Worker static assets serve the verified files on
the two routes in `wrangler.toml` when their hostnames are proxied. Unmatched
paths pass through to the existing sites. For DNS-only traffic, the Scapes
host serves the independent fallback. Verify the Cloudflare certificate and
the fallback before enabling proxying. To bypass the Worker, remove only its
punkscape.xyz route and redeploy, retaining the 1001.digital replica.

To restore the original collection to a Kubo node, decompress
`onedaypunks/collection.car.gz` and run `ipfs dag import collection.car`.
Confirm a recursive pin for `QmVtbahSw69pScLgwGUMTnVPR6FkVMeH5ntQimkn5bSD6y`
on the Scapes and 1001.digital nodes.
The archive preserves the original public artwork and metadata.

The 1001.digital host checks the public URL, the Scapes fallback, the GitHub
and Cloudflare replicas, and the original PNG on both nodes every five minutes
with a systemd timer. It checks DNS, TLS with a 14-day warning,
exact page hashes, image decoding and layout in sandboxed browser frames.
The direct check resolves the fallback via the DNS-only `ipfs.scapes.xyz`
record while verifying TLS for `punkscape.xyz`. Set `SCAPES_ORIGIN` in the
monitor if those services move apart.
Run `node onedaypunks/check.cjs` with `playwright-core` installed and
`CHROME` set to the local Chrome or Chromium executable to reproduce it.

GitHub Actions runs the same check independently at 06:17 UTC daily, on
manual dispatch and on pushes to `main` that change the check script, manifest
or availability workflow. If the retry fails, GitHub opens an issue. Close
it once the check passes again.

Redeploy the timer after changing the monitor or manifest with
`MONITOR_HOST="$BACKUP_HOST" onedaypunks/deploy-monitor.sh`.
The browser runs as a non-root user in a read-only container. Check the last
result with `systemctl show onedaypunks-monitor.service -p Result` and logs
with `journalctl -u onedaypunks-monitor.service`. Supply `ALERT_TO` on first
deployment to enable direct incident emails to a 1001.digital address.
The host retains that setting in `/etc/onedaypunks-monitor.env`. After the
browser retry fails, the host uses the website's existing sender to email
once per incident. A successful check resets the alert.

## License

[MIT](LICENSE)
