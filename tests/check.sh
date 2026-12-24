#!/usr/bin/env bash
set -euo pipefail

port=$1
key=$2
tests=$(cd "$(dirname "$0")" && pwd)
target=(-i "$tests/inventory" -e "ansible_port=$port" --private-key "$key")

export ANSIBLE_HOST_KEY_CHECKING=False
export ANSIBLE_PIPELINING=True
export ANSIBLE_SSH_ARGS='-F none -o IdentitiesOnly=yes -o ControlMaster=auto -o ControlPersist=60s'

log=$(mktemp "${TMPDIR:-/tmp}/check.XXXXXX")
trap 'rm -f "$log"' EXIT

play() {
  echo "== $1"
  ansible-playbook "${target[@]}" "$tests/$1" 2>&1 | tee "$log"
  if grep -qE '\[(DEPRECATION WARNING|DEPRECATED)\]' "$log"; then
    echo "$1 printed a deprecation warning" >&2
    return 1
  fi
}

ansible all "${target[@]}" -m ansible.builtin.wait_for_connection -a timeout=60

play test.yml

play test.yml
if ! grep -qE 'changed=0 ' "$log"; then
  echo 'The second run changed something' >&2
  exit 1
fi

play verify.yml
play settings.yml
