# Standard CI for the redis role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the redis role runs the standard CI of the 26 roles and is ready to publish from a tag.

**Architecture:** `ci.yml`, `tests/lint.sh` and `.ansible-lint` are copies of the files in
ansible-role-aliases. `tests/run.sh <image>` builds the test image and starts the systemd container from
the host; the checks inside it move unchanged to `tests/cases.sh`.

**Tech stack:** GitHub Actions, bash, Docker, ansible 14.7.0 (ansible-core 2.21.7), ansible-lint 26.11.1.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md)
in `michaelrigart/ansible-role-aliases`, step 5

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 5 runs on that pull request

## What is special here

- The role uses `ansible.posix`, so `tests/requirements.txt` also holds `ansible==14.7.0`.
- The container runs systemd. It keeps today's options: `SYS_ADMIN`, seccomp and AppArmor unconfined,
  a tmpfs on `/run` and `/run/lock`, the role mounted read-only, Docker's default network.
- The tests need an image built from `tests/Dockerfile`, which `tests/run.sh` now builds.

## Global constraints

- `ci.yml`, `tests/lint.sh` and `.ansible-lint` equal those of aliases byte for byte.
- `tests/requirements.txt` holds exactly `ansible==14.7.0`, `ansible-core==2.21.7`,
  `ansible-lint==26.11.1` and `cryptography==50.0.2`.
- `tasks`, `handlers`, `templates` and `defaults` do not change. A fault in the role itself is parked.
- Every YAML file directly in `tests/` is a playbook. That is already so: only `test.yml`.
- Containers and images have `redis` in their name; the script removes only the container it created.
- The role tests run on GitHub only, on the pull request. Local checks start no container.
- Nothing in this plan pushes a tag.

## Review focus

1. A check that fails inside the container: `run.sh` exits non-zero on the host (Tasks 2 and 5).
2. The container after a failed run: only the one this run created is removed, and the exit code is still
   the failure's (Task 2).
3. A copied file that differs from aliases (Tasks 1 and 3).
4. A system or check of the old workflow that no longer runs (the table below).

## Task 1: The lint contract

**Depends on:** nothing

**Files:** create `tests/lint.sh`; modify `.ansible-lint`, `tests/requirements.txt`

- [x] **Step 1:** Copy `tests/lint.sh` and `.ansible-lint` from aliases, and set the four pins.
- [x] **Step 2:** `tests/lint.sh` exits 0 with the pinned tools. With a second playbook
  `tests/broken.yml` that has an unknown play key it exits non-zero; remove that file.
- [x] **Step 3:** Commit: `Lint every test playbook with the shared settings`

## Task 2: One entry point for the tests

**Depends on:** Task 1 (`tests/requirements.txt` goes into the image)

**Files:** rename `tests/run.sh` to `tests/cases.sh` with `git mv`; create `tests/run.sh`; modify
`README.md` (Tests)

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when every check passes in a
fresh container of that image. Without an image it prints `usage: tests/run.sh <image>` and fails.

- [x] **Step 1:** Rename. `cases.sh` keeps its content byte for byte.
- [x] **Step 2:** Write `tests/run.sh`:

  ```bash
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

  for _ in {1..60}; do
    state=$(docker exec "$container" systemctl is-system-running 2>/dev/null || true)
    [[ $state == running || $state == degraded ]] && break
    sleep 1
  done
  if [[ $state != running && $state != degraded ]]; then
    echo "FAIL: systemd did not start: $state" >&2
    exit 1
  fi

  docker exec "$container" /role/tests/cases.sh
  ```

- [x] **Step 3:** `bash -n` accepts both scripts. Without an argument `run.sh` prints the usage and exits
  non-zero.
- [x] **Step 4:** Run it with a stand-in `docker` first on the `PATH` that records its arguments. For both
  images it builds from that image, creates the container with the options of the old workflow, starts
  it, runs `/role/tests/cases.sh` in it and removes the id that `create` printed, exit 0. When `start` or
  `exec` fails with code 42, it exits 42 and removes that id, also when the removal itself fails. When
  `build` or `create` fails, a name that is already taken included, it exits non-zero and removes nothing.
  The checks start only once systemd is `running` or `degraded`; if it never is, the script exits 1.
- [x] **Step 5:** Replace the commands under Tests in the README with `tests/run.sh debian:13` and
  `tests/lint.sh`. The note on `vm.overcommit_memory` stays.
- [x] **Step 6:** Commit: `Start the role's tests from the host`

## Task 3: The workflow

**Depends on:** Tasks 1 and 2 (it calls both scripts)

**Files:** modify `.github/workflows/ci.yml`

- [x] **Step 1:** Copy the file from aliases. The image list is the same, so nothing in it changes.
- [x] **Step 2:** The blob ids of all three copied files equal those of aliases, and `tests/lint.sh`
  passes.
- [x] **Step 3:** Commit: `Run the standard CI and publish from a version tag`

## Task 4: Metadata and README

**Depends on:** nothing

**Files:** modify `meta/main.yml`, `README.md`

- [x] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`, and use
  `michaelrigart.redis` in the README's example.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `redis`, namespace
  `michaelrigart`, no error. `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`.
- [x] **Step 3:** `tests/lint.sh` passes.
- [x] **Step 4:** Commit: `Publish under the michaelrigart namespace`

## Task 5: On GitHub

**Depends on:** Tasks 1 to 4, the final review and Codex's approval

- [ ] **Step 1:** Right before the pre-merge review, compare the copied files with aliases again. Copy
  them again if they changed.
- [ ] **Step 2:** Push the branch and open the PR, with the table below and a link to the spec. `lint`,
  both `role` jobs and `ci` are green, both `role` logs end with `all passed`, and `publish` is skipped.
- [ ] **Step 3:** Push one commit that expects mode `600` instead of `640` in `cases.sh`. Both `role` jobs
  turn red with `FAIL: permissions of /etc/redis/redis.conf`, and so does `ci`. Then put the branch back
  on the reviewed head with `--force-with-lease`, and wait for green.
- [ ] **Step 4:** The PR stays on hold until the `publish` job of aliases `v1.0.0` is green and the copied
  files still equal those on the `main` of aliases.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint`, profile `production`, offline | the same, plus `strict`: a warning fails too |
| No deprecation warning in either | the same |
| Test image from `tests/Dockerfile`, for `ubuntu:24.04` and `debian:13` | built by `tests/run.sh`, for the same two |
| Container options in the workflow | the same options, in `tests/run.sh` |
| `tests/run.sh` inside the container | `tests/cases.sh`, unchanged, started by `tests/run.sh` |
| On pull requests | the same, and on pushes to `main` and version tags |
