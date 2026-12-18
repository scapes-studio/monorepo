"""Generate all embeds from the original IPFS archive without network access."""

import base64
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = 'QmVtbahSw69pScLgwGUMTnVPR6FkVMeH5ntQimkn5bSD6y'
CAR_SHA256 = '549287c2ed8264a9ad3cf7573eccc13cb707d5649f2a44cb2c6174c6e89fb6f4'
HERE = Path(__file__).resolve().parent
COUNT = 10_000


def restore(directory):
    archive = directory / 'collection.car'
    with gzip.open(HERE / 'collection.car.gz') as source, archive.open('wb') as target:
        shutil.copyfileobj(source, target)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != CAR_SHA256:
        raise ValueError('Unexpected CAR checksum')

    def offline(*args):
        subprocess.run(
            ['ipfs', '--offline', *args], check=True,
            env={**os.environ, 'IPFS_PATH': str(directory / 'repo')},
            stdout=subprocess.DEVNULL,
        )

    offline('init', '--profile=test', '--empty-repo')
    offline('dag', 'import', str(archive))
    offline('pin', 'ls', '--type=recursive', ROOT)
    offline('get', '--output', str(directory / 'tokens'), ROOT)
    return directory / 'tokens'


def render(token, source):
    title = f"One Day I'll Be A Punk #{token}"
    metadata = json.loads((source / 'metadata.json').read_bytes())
    url = f'https://punkscape.xyz/onedaypunks/{token}/embed'
    if metadata['animation_url'] != url or metadata['name'] != title:
        raise ValueError(f'Unexpected metadata for {token}')
    png = (source / 'image.png').read_bytes()
    if not png.startswith(b'\x89PNG\r\n\x1a\n'):
        raise ValueError(f'Invalid image for {token}')
    data = base64.b64encode(png).decode('ascii')
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} | Scapes</title>
<link rel="icon" href="data:,">
<style>
body {{ background: #000; margin: 0; height: 100vh; height: 100dvh; display: grid; place-items: center }}
img {{ max-width: 100vw; max-height: 100vh; max-height: 100dvh; image-rendering: pixelated }}
</style>
</head>
<body><img alt="{title}" src="data:image/png;base64,{data}"></body>
</html>
""".encode()


def main():
    hashes = (HERE / 'manifest.sha256').read_text().splitlines()
    if len(hashes) != COUNT:
        raise ValueError('Expected exactly 10,000 checksums')
    with tempfile.TemporaryDirectory() as temp:
        tokens = restore(Path(temp))
        if {path.name for path in tokens.iterdir()} != set(map(str, range(COUNT))):
            raise ValueError('Unexpected collection IDs')
        for token, expected in enumerate(hashes):
            page = render(token, tokens / str(token))
            relative = f'onedaypunks/{token}/embed.html'
            digest = hashlib.sha256(page).hexdigest()
            if expected != f'{digest}  {relative}':
                raise ValueError(f'Embed checksum mismatch for {token}')
            path = HERE / 'dist' / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(page)
    print(f'Built and verified {COUNT:,} self-contained embeds from {ROOT}')


if __name__ == '__main__':
    main()
