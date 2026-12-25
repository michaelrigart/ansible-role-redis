#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

image="redis-role-test:${1//[^a-zA-Z0-9.]/-}"
docker build -t "$image" --build-arg BASE="$1" tests

container=$(docker create --name "redis-role-test-$$" --cap-add SYS_ADMIN \
  --security-opt seccomp=unconfined --security-opt apparmor=unconfined \
  --tmpfs /run --tmpfs /run/lock -v "$PWD:/role:ro" "$image")
trap 'docker rm -f "$container" >/dev/null || true' EXIT
docker start "$container"
docker exec "$container" /role/tests/cases.sh
