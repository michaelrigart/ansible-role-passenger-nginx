#!/usr/bin/env bash
set -euo pipefail

log=$(mktemp "${TMPDIR:-/tmp}/strict.XXXXXX")
trap 'rm -f "$log"' EXIT

"$@" 2>&1 | sed -E '/CryptographyDeprecationWarning:? DSA is deprecated/d' | tee "$log"
if grep -qE '\[(DEPRECATION WARNING|DEPRECATED)\]|DeprecationWarning' "$log"; then
  echo "This command printed a deprecation warning: $*" >&2
  exit 1
fi
