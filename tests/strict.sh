#!/usr/bin/env bash
set -euo pipefail

log=$(mktemp "${TMPDIR:-/tmp}/strict.XXXXXX")
trap 'rm -f "$log"' EXIT

"$@" 2>&1 | tee "$log"
if grep -qE '\[(DEPRECATION WARNING|DEPRECATED)\]' "$log"; then
  echo "This command printed a deprecation warning: $*" >&2
  exit 1
fi
