#!/usr/bin/env bash
set -euo pipefail

export PYTHONWARNINGS='ignore:DSA is deprecated'

log=$(mktemp "${TMPDIR:-/tmp}/strict.XXXXXX")
trap 'rm -f "$log"' EXIT

"$@" 2>&1 | tee "$log"
if grep -qE '\[(DEPRECATION WARNING|DEPRECATED)\]|DeprecationWarning' "$log"; then
  echo "This command printed a deprecation warning: $*" >&2
  exit 1
fi
