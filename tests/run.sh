#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

name=passenger-nginx-test-$$
work=$(mktemp -d "${TMPDIR:-/tmp}/$name.XXXXXX")
log=$work/log

cleanup() {
  docker rm -f "$name" >/dev/null 2>&1 || true
  docker rmi -f "$name" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

export ANSIBLE_DEPRECATION_WARNINGS=true
export ANSIBLE_HOST_KEY_CHECKING=False
export ANSIBLE_PIPELINING=True
export ANSIBLE_SSH_ARGS="-F none -o IdentitiesOnly=yes -o UserKnownHostsFile=$work/known_hosts -o ControlMaster=auto -o ControlPersist=60s"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

run() {
  "$@" -i tests/inventory -e "ansible_port=$port" --private-key "$work/key" 2>&1 | tee "$log"
  if grep -Eiq 'deprecat(ion ?warning|ed\])' "$log"; then
    fail 'a deprecation warning'
  fi
}

play() {
  echo "== $1"
  run ansible-playbook "tests/$1"
}

ssh-keygen -q -t ed25519 -N '' -f "$work/key"
docker build --build-arg "BASE=$1" -t "$name" tests
docker run -d --name "$name" --cgroupns=private --security-opt writable-cgroups=true \
  --tmpfs /run --tmpfs /run/lock --tmpfs /tmp -p 127.0.0.1::22 "$name"
docker cp "$work/key.pub" "$name:/root/.ssh/authorized_keys"
docker exec "$name" chown root:root /root/.ssh/authorized_keys
port=$(docker port "$name" 22/tcp)
port=${port##*:}

run ansible all -m ansible.builtin.wait_for_connection -a timeout=60
play test.yml
play test.yml
grep -q 'changed=0 ' "$log" || fail 'the second run changed something'
play verify.yml
play settings.yml
echo PASS
