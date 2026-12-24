Ansible Redis Role
==================

An Ansible role for installing Redis on Ubuntu and Debian, from the system's own packages.

Requirements
------------

- Ubuntu 24.04 (Redis 7.0) or Debian 13 (Redis 8.0)
- ansible-core 2.21 or later
- The `ansible.posix` collection. The `ansible` package contains it; with `ansible-core` alone, install
  it with `ansible-galaxy collection install ansible.posix`

Role Variables
--------------

```yaml
redis_update_kernel: define if you want to update the kernel for vm overcommit; Allowed settings: true, false
redis_service_state: indicates the service state; Allowed settings: started, stopped
redis_service_enabled: indicates if the service needs to be enabled on boot; Allowed settings: true, false
redis_conf: dictionary with all needed configuration parameters. This is a dictionary where the key / value pairs are used. A value is text, a number or, in some cases, a list. Quote yes and no. See defaults for a better example
```

Example Playbook
----------------

```yaml
- hosts: servers
  roles:
    - role: MichaelRigart.redis
      become: true
```

Changes for existing users
--------------------------

- **Redis comes from the system's own packages.** `redis_ppa` no longer exists, and a playbook that still
  sets it gets no message. The role does not remove a PPA that an earlier version added. Such a PPA can
  make `apt update` fail or keep supplying Redis, so first delete its file from
  `/etc/apt/sources.list.d/`. The role also does not replace a Redis that is already installed.
- **The kernel setting is in `/etc/sysctl.d/99-zz-redis.conf`,** no longer in `/etc/sysctl.conf`, which
  Debian 13 does not read at boot. It wins over a value in the old file, which the role leaves alone.
  With `redis_update_kernel: false` the role does not write the new file; it does not remove it either.
- **`redis_service_state: stopped` keeps Redis stopped.** A changed configuration used to start it again.
- **The default of `redis_service_enabled` is now `true`** in place of the text `'yes'`. The role accepts
  both.
- **The first run with this version can restart Redis once,** because it may write `redis.conf` in a
  different order.

Tests
-----

The tests run the role in a container, here for Debian 13; use `ubuntu:24.04` for the other system:

```shell
docker build -t redis-role-test --build-arg BASE=debian:13 tests
docker run -d --name redis-role --cap-add SYS_ADMIN \
  --security-opt seccomp=unconfined --security-opt apparmor=unconfined \
  --tmpfs /run --tmpfs /run/lock -v "$PWD:/role:ro" redis-role-test
docker exec redis-role /role/tests/run.sh
docker rm -f redis-role
```

They set `vm.overcommit_memory` to 1 on the machine that runs Docker, until that restarts. The linter and
its versions are in `tests/requirements.txt`; run `ansible-lint --offline` from the repository.

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
