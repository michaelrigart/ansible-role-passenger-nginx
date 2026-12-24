#!/usr/bin/env bash
set -euo pipefail

log=$(mktemp "${TMPDIR:-/tmp}/strict.XXXXXX")
trap 'rm -f "$log"' EXIT
upstream='(WARNING +)?[^ ]+:[0-9]+:? CryptographyDeprecationWarning:? DSA is deprecated and support will be removed in a future release\. Use a more modern signature algorithm\.'

"$@" 2>&1 | sed -E "/^$upstream\$/d" | tee "$log"
if grep -qE '\[(DEPRECATION WARNING|DEPRECATED)\]|DeprecationWarning' "$log"; then
  echo "This command printed a deprecation warning: $*" >&2
  exit 1
fi
