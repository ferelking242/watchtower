#!/usr/bin/env python3
"""Scramble a diagnostics token for `DiagnosticsUploader`.

Usage: python3 scripts/diag_token.py <token>
Prints the three Dart constants to paste into `_tokenParts`.

The scramble is XOR with a fixed key plus base64, cut in three: enough that the
token never shows up as a literal in the APK snapshot, nothing more. A build can
always override it with --dart-define=WT_DIAG_TOKEN=...
"""

import base64
import sys

KEY = "watchtower-diag-v1"


def encode(token: str) -> list[str]:
    scrambled = bytes(b ^ ord(KEY[i % len(KEY)]) for i, b in enumerate(token.encode()))
    blob = base64.b64encode(scrambled).decode()
    third = len(blob) // 3
    return [blob[:third], blob[third : 2 * third], blob[2 * third :]]


def decode(parts: list[str]) -> str:
    raw = base64.b64decode("".join(parts))
    return bytes(b ^ ord(KEY[i % len(KEY)]) for i, b in enumerate(raw)).decode()


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    token = sys.argv[1].strip()
    parts = encode(token)
    assert decode(parts) == token
    for part in parts:
        print(f"    '{part}',")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
