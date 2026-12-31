#!/usr/bin/env python3
"""Write the `app-update.json` descriptor published next to an Android APK.

The feed contract was established by the previous release pipeline and is read
by the in-app updater, so the field names and the asset naming
(`Watchtower-<version>-b<code>-<abi>-release.apk`) are kept verbatim.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apk", required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--build-number", required=True, type=int)
    parser.add_argument("--abi", default="arm64-v8a")
    parser.add_argument("--tag", default="android-latest")
    parser.add_argument("--notes-file")
    parser.add_argument("--out", default="app-update.json")
    args = parser.parse_args()

    apk = Path(args.apk)
    notes = ""
    if args.notes_file and Path(args.notes_file).exists():
        notes = Path(args.notes_file).read_text(encoding="utf-8")

    server = os.environ.get("GITHUB_SERVER_URL", "https://github.com")
    repo = os.environ.get("GITHUB_REPOSITORY", "ferelking242/watchtower")
    document = {
        "version": args.version,
        "buildNumber": args.build_number,
        "platform": "android",
        "channel": "stable",
        "abi": args.abi,
        "sha256": sha256_of(apk),
        "size": apk.stat().st_size,
        "publishedAt": datetime.datetime.now(datetime.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        ),
        "releaseNotes": notes,
        "releaseUrl": f"{server}/{repo}/releases/tag/{args.tag}",
    }
    Path(args.out).write_text(json.dumps(document, indent=2), encoding="utf-8")
    print(f"{args.out}: {document['version']} ({document['buildNumber']}) "
          f"{document['size']} octets {document['sha256'][:12]}…")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
