# Modernize the Redis Role Implementation Plan

**Status:** Completed. Do not run it again.

> **For agentic workers:** the tasks are small and build on each other, so the line's own session
> executes them in order. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** the role installs and configures Redis on Ubuntu 24.04 and Debian 13 with current Ansible,
and CI proves it on every PR.

**Architecture:** a systemd container per system runs the real role through `tests/run.sh`. That
script exists first and fails on today's role; the role files then make it pass; CI runs the same
commands.

**Tech Stack:** ansible 14.2.0 (ansible-core 2.21, `ansible.posix` 2.2.2), ansible-lint 26.11.1,
Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-role-design.md`

## Global Constraints

- Only this repository, on `feat/modernize`. Never `master`.
- Pins: `ansible==14.2.0`, `ansible-lint==26.11.1`, `cryptography==50.0.1`;
  `actions/checkout` `3d3c42e5aac5ba805825da76410c181273ba90b1` (v7.0.1);
  `actions/setup-python` `6d4fd22b20465ccc0f7354476588e8df7c9ca0e0` (v7.1.0). No other dependency.
- Every variable except `redis_ppa`, all Redis settings and values, the tags `package`,
  `configuration` and `service`, and the handler name `redis_restart` keep working.
- No output holds `[DEPRECATION WARNING]`. `ansible-lint` passes profile `production`.
- A shell check never pipes into `grep -q`: with `pipefail` that fails at random (seen in 53 of 500
  runs).

## Review Focus

- A YAML boolean in `redis_conf` (`appendonly: yes` without quotes): today the play stops before it
  writes anything. It must keep doing so, and not write `True`, which Redis refuses at start. Task 1.
- An older `vm.overcommit_memory` value in `/etc/sysctl.conf`: the role's value wins at boot. Task 1.
- `redis_update_kernel` as text (`no`): the kernel file is not written. Task 1.
- Another playbook that notifies `redis_restart`: the role's own task notifies that name, so the
  changed-setting case covers it. Task 1.

---

### Task 1: The test setup, failing on today's role

**Depends on:** nothing.

**Files:**
- Create: `tests/Dockerfile`, `tests/requirements.txt`, `tests/run.sh` (executable),
  `tests/roles/redis` (symbolic link to `../..`)
- Modify: `tests/test.yml`, `tests/inventory`

**Interfaces:**
- Produces: an image built with `--build-arg BASE=<image>` from the folder `tests`, whose tools are in
  `/opt/ansible/bin`; `tests/run.sh`, run inside it with the repository at `/role`, which prints
  `all passed` and exits 0, or prints `FAIL: <reason>` and exits 1.

- [x] **Step 1: Write the image.** From `${BASE}`: `procps python3-apt python3-venv sudo systemd
  systemd-sysv`; a virtual environment `/opt/ansible` with `--system-site-packages` and
  `requirements.txt`; a drop-in for `redis-server.service` with `PrivateUsers=no`; a command that
  remounts `/sys/fs/cgroup` and `/proc/sys` writable and then runs `/sbin/init`.
- [x] **Step 2: Write the play.** `tests/test.yml` applies `role: redis` to all hosts with
  `become: true`; `tests/inventory` is `localhost ansible_connection=local`.
- [x] **Step 3: Write `tests/run.sh`** with these cases, in this order:

  | Case | Assertions |
  |---|---|
  | `vm.overcommit_memory = 0` added to `/etc/sysctl.conf`, then a first run | service active and enabled; `redis-cli ping` is `PONG`; `config get dbfilename` is `redis.rdb`; `stat -c '%a %U %G' /etc/redis/redis.conf` is `640 redis redis`; the last `vm.overcommit_memory` line of `systemd-sysctl --cat-config` is `1` |
  | second run | the recap has `changed=0` and `failed=0` |
  | `redis_conf` with `port: 6380` as a number and `save: ["900 1", "60 100"]` | on port 6380, `config get save` is `900 1 60 100` |
  | `redis_conf` with `appendonly: true` | the play fails; the checksum of `redis.conf` is unchanged |
  | the role's sysctl file removed, then `-e redis_service_state=stopped -e redis_update_kernel=no` | the play succeeds; that file is still absent; the service is not active |
  | all output so far | no `DEPRECATION WARNING` |

- [x] **Step 4: Run it on both images**, each in a fresh container that is removed afterwards, whether
  the script passed or failed. Nothing reuses a container: the first case needs a clean install.

  ```
  docker build -t redis-role-test:<name> --build-arg BASE=<image> tests
  docker run -d --name redis-role-<name> --cap-add SYS_ADMIN \
    --security-opt seccomp=unconfined --security-opt apparmor=unconfined \
    --tmpfs /run --tmpfs /run/lock -v "$PWD:/role:ro" redis-role-test:<name>
  docker exec redis-role-<name> /role/tests/run.sh
  docker rm -f redis-role-<name>
  ```

  Expected: FAIL on both, `The 'ansible.builtin.include' action plugin has been removed`.
- [x] **Step 5: Commit** as `Test the role in Ubuntu 24.04 and Debian 13 containers`.

### Task 2: The role files

**Depends on:** Task 1 (its script is this task's test).

**Files:**
- Create: `.ansible-lint` (`profile: production`)
- Modify: `tasks/main.yml`, `tasks/package.yml`, `tasks/configuration.yml`, `handlers/main.yml`,
  `templates/redis.conf.j2`, `defaults/main.yml`, `meta/main.yml`

- [x] **Step 1: Tasks.** `ansible.builtin.import_tasks` with the tags `package` and `configuration`,
  and the service task with `service`. The PPA task goes. The template gets `owner: redis`,
  `group: redis`, `mode: "0640"`. The kernel task is `ansible.posix.sysctl` with
  `sysctl_file: /etc/sysctl.d/99-zz-redis.conf` and `when: redis_update_kernel | bool`.
- [x] **Step 2: Handler.** `Restart Redis`, `listen: redis_restart`,
  `when: redis_service_state != 'stopped'`.
- [x] **Step 3: Template.** `redis_conf.items()`; one line for text or a number
  (`v is string or v is integer or v is float`), else one line per list item. Jinja's `integer`
  excludes booleans, so a boolean still stops the play.
- [x] **Step 4: Defaults and metadata.** Remove `redis_ppa`; `redis_service_enabled: true`;
  `daemonize: 'yes'` without the space. Metadata: `galaxy_tags` `database`, `nosql`, `redis`;
  `min_ansible_version: "2.21"`; `license: GPL-3.0-only`; platforms Ubuntu `noble` and Debian
  `trixie`; no `role_name` or `namespace`.
- [x] **Step 5: Run** the script on both images as in Task 1. Expected: `all passed`, twice.
- [x] **Step 6: Lint.** `ansible-playbook --syntax-check -i tests/inventory tests/test.yml` and
  `ansible-lint --offline`. Expected: exit 0, no deprecation warning.
- [x] **Step 7: Revert checks,** each on a scratch copy, in a container named after the check
  (`redis-role-revert-<check>`) and removed afterwards, and each expected to fail: `iteritems()`; the
  sysctl file named `99-redis.conf` (Ubuntu); the handler without its `when`; the kernel task
  without its `when`; the template's test as `v is string or v is number`, which lets a boolean through
  and leaves the other cases passing.
- [x] **Step 8: Commit** as `Bring the role up to date with ansible-core 2.21`.

### Task 3: CI and the README

**Depends on:** Tasks 1 and 2 (it runs their commands).

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `README.md`

- [x] **Step 1: Workflow.** `on: pull_request`, `permissions: contents: read`, runner `ubuntu-24.04`,
  checkout with `persist-credentials: false`. Job `lint`: Python 3.13, `tests/requirements.txt`, the
  syntax check and `ansible-lint --offline`, failing when either prints `DEPRECATION WARNING`. Job
  `role`: a matrix of `ubuntu:24.04` and `debian:13`, `fail-fast: false`, with the `docker`
  commands of Task 1; the runner is thrown away, so the last one is left out.
- [x] **Step 2: README.** Supported systems and versions; the `ansible.posix` collection and the
  command for `ansible-core` alone; the current variables; `Changes in this version` with the
  package source, the PPA step to do first, the kernel file, and `stopped`; how to run the tests,
  with the note that they set `vm.overcommit_memory` on the Docker host until it restarts.
- [x] **Step 3: Check.** `ansible-lint --offline` covers the workflow file; the README's commands are
  the ones that ran in Task 2. The workflow itself is proven on the PR.
- [x] **Step 4: Commit** as `Run the checks on every pull request`, with the README in a commit of its
  own, `Document the supported systems and the changes`.

### Finish

In this order, so that every check and review reads the commit that merges:

- [ ] Commit the spec with `**Status:** Implemented` and a link that finds the PR by its branch:
  `https://github.com/michaelrigart/ansible-role-redis/pulls?q=is%3Apr+head%3Afeat%2Fmodernize`. The
  PR's number does not exist yet, and a commit after the last review would need another review.
- [ ] On that commit: `tests/run.sh` on both images, the syntax check and the linter.
- [ ] Final branch review, then the pre-merge review. A fix is a new commit, and both checks and the
  pre-merge review run again on it.
- [ ] Push, open the PR and wait for CI.
