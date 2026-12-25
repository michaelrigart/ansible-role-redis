#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

config=/etc/redis/redis.conf
sysctl_file=/etc/sysctl.d/99-zz-redis.conf
log="$(mktemp)"

play() { /opt/ansible/bin/ansible-playbook -i inventory test.yml "$@" 2>&1 | tee -a "$log"; }
fail() { echo "FAIL: $1" >&2; exit 1; }
setting() { redis-cli -p "$1" config get "$2" | tail -n 1; }

echo "== first run, with an older kernel value in /etc/sysctl.conf"
echo "vm.overcommit_memory = 0" >> /etc/sysctl.conf
play
systemctl is-active --quiet redis-server || fail "Redis is not running"
systemctl is-enabled --quiet redis-server || fail "Redis is not enabled"
[ "$(redis-cli ping)" = PONG ] || fail "Redis does not answer"
[ "$(setting 6379 dbfilename)" = redis.rdb ] || fail "the role's configuration is not loaded"
[ "$(stat -c '%a %U %G' "$config")" = "640 redis redis" ] || fail "permissions of $config"
at_boot="$(/usr/lib/systemd/systemd-sysctl --cat-config | grep '^vm.overcommit_memory' | tail -n 1)"
[ "${at_boot//[[:space:]]/}" = "vm.overcommit_memory=1" ] || fail "kernel value at boot: $at_boot"

echo "== second run"
play | grep 'changed=0 .*failed=0' || fail "the second run changed something"

echo "== changed settings"
play -e '{"redis_conf": {"port": 6380, "bind": "127.0.0.1", "dir": "/var/lib/redis", "save": ["900 1", "60 100"]}}'
[ "$(setting 6380 save)" = "900 1 60 100" ] || fail "a changed setting is not active"

echo "== a boolean setting is refused"
before="$(sha256sum "$config")"
if play -e '{"redis_conf": {"appendonly": true}}'; then fail "a boolean setting is accepted"; fi
[ "$(sha256sum "$config")" = "$before" ] || fail "a refused setting changed $config"

echo "== stopped, without the kernel setting"
rm "$sysctl_file"
play -e redis_service_state=stopped -e redis_update_kernel=no
grep -q '^port 6379$' "$config" || fail "a changed setting is not written while Redis is stopped"
[ ! -e "$sysctl_file" ] || fail "the kernel value is managed although that is off"
state="$(systemctl show --property ActiveState --value redis-server)"
[ "$state" = inactive ] || fail "Redis must be stopped but is $state"

if grep -q 'DEPRECATION WARNING' "$log"; then fail "deprecation warning"; fi
echo "all passed"
