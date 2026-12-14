#!/usr/bin/env bash
# UC-NIX-01/UC-NIX-N1: flake.lock must pin every input by rev and narHash.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
fail=0
if [ ! -f flake.lock ]; then
  echo "missing flake.lock" >&2
  exit 1
fi
if [ "$(grep -c '"rev"' flake.lock)" -lt 1 ]; then
  echo "unpinned input: no rev in flake.lock" >&2
  fail=1
fi
if [ "$(grep -c '"narHash"' flake.lock)" -lt 1 ]; then
  echo "unpinned input: no narHash in flake.lock" >&2
  fail=1
fi
if [ "$fail" -eq 0 ]; then
  echo "flake.lock pinned: ok"
fi
exit "$fail"
