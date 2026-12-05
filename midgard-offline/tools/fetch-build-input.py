"""Retrieve the owner's authenticated draft build input and verify the exact PCK."""
from pathlib import Path
import hashlib
import json
import os
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def fetch():
    pin = json.loads((ROOT / 'review/upstream-0.2.13-update.json').read_text())['observed_merged_pck']
    output = ROOT / 'work/pinned-input/source-0213.pck'
    output.parent.mkdir(parents=True, exist_ok=True)
    if not output.exists():
        if not os.environ.get('GH_TOKEN'):
            raise ValueError('Authenticated Actions token needed for the private draft input')
        # GitHub's release-by-tag endpoint omits drafts. Fetch the pinned asset
        # by ID with the existing authorized build job's contents:write token.
        # Read-only Actions tokens cannot retrieve this draft release asset.
        asset = json.loads((ROOT / 'config/github-build-input.json').read_text())
        if asset['repository'] != 'ronvotri/rag-svv' or not isinstance(asset['asset_id'], int):
            raise ValueError('Unexpected build input repository/asset')
        part = output.with_suffix('.part')
        with part.open('wb') as stream:
            subprocess.run(['gh', 'api', '-H', 'Accept: application/octet-stream',
                'repos/ronvotri/rag-svv/releases/assets/' + str(asset['asset_id'])], stdout=stream, check=True)
        part.replace(output)
    with output.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    if output.stat().st_size != pin['size'] or digest != pin['sha256']:
        raise ValueError('Draft build input differs from the independently pinned 0.2.13 PCK')
    print('Pinned private input verified:', digest)


if __name__ == '__main__':
    fetch()
