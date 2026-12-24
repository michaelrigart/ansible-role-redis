# Bring the Redis role up to date with current Ansible

**Status:** Implemented in the
[pull request from `feat/modernize`](https://github.com/michaelrigart/ansible-role-redis/pulls?q=is%3Apr+head%3Afeat%2Fmodernize)
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations"
**Size:** about 150 lines of non-test code (added plus deleted), plus about 70 lines of test files. It
rests on a scratch version of the role files that passes the linter, and one workflow.

## Summary

- **Goal.** The role installs and configures Redis on Ubuntu 24.04 and Debian 13 with current Ansible.
- **Done when.** A real run works on both systems, the syntax check and `ansible-lint` pass without
  deprecation warnings, and a GitHub Actions workflow proves all of it on every PR.
- **Package source.** Redis comes from the system's own archive. `redis_ppa` is gone, because the PPA
  it names no longer exists.
- **Two more behaviour changes.** The kernel setting moves to `/etc/sysctl.d/99-zz-redis.conf`, and
  `redis_service_state: stopped` now keeps Redis stopped after a configuration change.
- **Unchanged.** Every other variable, all Redis settings and the `redis_restart` handler name.
- **New requirement.** The `ansible.posix` collection, which the `ansible` package already contains.

## Mandate

- **Goal.** Make the role correct on Ubuntu 24.04 and Debian 13 with ansible 14.2 / ansible-core 2.21,
  keeping its variables and behaviour except where this spec names a change.
- **Done when.**
  1. On `ubuntu:24.04` and `debian:13`, `tests/run.sh` passes: every case under Tests.
  2. `ansible-playbook --syntax-check` and `ansible-lint` (profile `production`) exit 0, and no output
     contains `[DEPRECATION WARNING]`.
  3. A GitHub Actions workflow runs 1 and 2 on every pull request, and it is green on this PR.
  4. The README names each behaviour change, the supported systems and the collection.
- **May touch.** Only the repository `michaelrigart/ansible-role-redis`, on `feat/modernize`. Not
  `master`, not the forge's settings, not the sibling role repositories.
- **Increments.** One.
- **Dependencies.** Each was looked up at its registry, is the intended project, and is more than
  seven days old. The role itself needs `ansible.posix` (https://galaxy.ansible.com/ui/repo/published/ansible/posix/),
  which `ansible` 14.2.0 contains as 2.2.2. The rest is for CI only:
  - `ansible` 14.2.0, https://pypi.org/project/ansible/
  - `ansible-lint` 26.11.1, https://pypi.org/project/ansible-lint/
  - `cryptography` 50.0.1, https://pypi.org/project/cryptography/
  - `actions/checkout` v7.0.1 (`3d3c42e5aac5ba805825da76410c181273ba90b1`),
    https://github.com/actions/checkout
  - `actions/setup-python` v7.1.0 (`6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`),
    https://github.com/actions/setup-python
  - The official Docker Hub images `ubuntu:24.04` and `debian:13`, with systemd, sudo, procps and
    Python from their own archives. These follow the tag, not a digest.
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. The linter reports something new: I change the code. I silence a rule only where it is wrong for
     this role, on that one line, with the reason in the PR.
  2. CI behaves differently from the local containers: I change the workflow or the test files, never
     what the role does.
  3. GitHub Actions turns out to be disabled for the repository: I park the switch for you and open
     the PR with CI marked as not run.

## What is there now

Verified on 2026-12-24 with ansible-core 2.21 in systemd containers, unless a source is named.

- The role does not parse: `include` was removed from ansible-core.
- The template calls `iteritems()`, which Python 3 does not have. The syntax check and the linter both
  pass with that call in place, so only a real run finds it.
- `ppa:rwky/redis` is gone: its Launchpad page and API both answer 404.
- Ubuntu 24.04 ships Redis 7.0.15 and Debian 13 ships 8.0.2. Both start with the role's current
  settings. The old names (`slave-*`, `*-ziplist-*`, `lua-time-limit`) are accepted as aliases, except
  `list-max-ziplist-entries` and `list-max-ziplist-value`, which Redis accepts and ignores.
- Debian 13 no longer reads `/etc/sysctl.conf` at boot
  ([release notes, 5.1.15](https://www.debian.org/releases/trixie/release-notes/issues.en.html#etc-sysctl-conf-is-no-longer-honored)),
  and that is where the `sysctl` module writes by default. The overcommit setting would be lost at the
  next reboot. Both systems read `/etc/sysctl.d/`.
- With `redis_service_state: stopped` and a changed configuration, the role stops Redis and its
  handler then starts it again.
- `redis_update_kernel` given as text (`-e redis_update_kernel=no`, or a quoted value) now fails:
  ansible-core 2.21 only accepts a boolean in a condition.
- `tests/test.yml` names the role `../../ansible-role-redis`. In a checkout with any other folder name
  that is another copy of the role, or none.
- There is no CI.

## Design

**Role files**

- `tasks/main.yml`: static imports in place of `include`, with the same three tags (`package`,
  `configuration`, `service`).
- `tasks/package.yml`: the PPA task is removed; `redis-server` is installed with
  `ansible.builtin.apt`.
- `tasks/configuration.yml`: the template gets owner and group `redis` and mode `"0640"`, which is what
  the package ships and the role keeps today. The kernel setting uses `ansible.posix.sysctl` with
  `sysctl_file: /etc/sysctl.d/99-zz-redis.conf`, and its condition accepts text as well as a boolean.
  The name sorts after Ubuntu's `99-sysctl.conf`, a link to `/etc/sysctl.conf`, so the role's value
  wins at boot over any value in that file, as it does today. That file itself is not touched.
- `handlers/main.yml`: a handler with a readable name that listens to `redis_restart`, so a playbook
  that notifies that name keeps working. It does nothing when `redis_service_state` is `stopped`.
- `templates/redis.conf.j2`: `items()`, and a number is accepted as a value next to text and lists.
- `defaults/main.yml`: `redis_ppa` is removed; `redis_service_enabled` becomes a real boolean; the
  stray space in `daemonize` goes. All other settings keep their names and values.
- `meta/main.yml`: `galaxy_tags` in place of `categories`; `min_ansible_version: "2.21"`; platforms
  Ubuntu `noble` and Debian `trixie`. These are the versions the tests cover; Ansible does not enforce
  them. The Galaxy name stays as it is.
- `README.md`: the supported systems, the collection, the variables as they are now, and the changes.

A playbook that still sets `redis_ppa` gets the system's package without a message. The role does not
remove a PPA that an earlier version added: that source may be broken, which fails `apt update`, or may
still win over the system's package. The README says both, and gives the step to do first on such a
server: remove the PPA's file from `/etc/apt/sources.list.d/`.

**Checks**

- `tests/test.yml` uses the role as `redis`, found through a committed link `tests/roles/redis` to the
  repository root. It then tests its own checkout whatever the folder is called.
- `tests/requirements.txt` holds the three Python pins; the lint job and the test image both read it.
  `cryptography` is pinned because version 51 makes ansible-core print a deprecation warning.
- `tests/Dockerfile` builds an image with systemd and those tools from either base image. It turns off
  one setting of the packaged service, `PrivateUsers`, which a container cannot provide.
- `tests/run.sh` runs inside that container with the repository mounted read-only. CI and a developer
  use the same `docker` commands; the README lists them.
- `.ansible-lint` sets the `production` profile.
- `.github/workflows/ci.yml` runs on `pull_request` with read-only permissions and actions pinned by
  commit. One job runs the syntax check and the linter; a second runs `tests/run.sh` on each of the two
  images.

## Tests

`tests/run.sh` applies `tests/test.yml` in this order and stops at the first failure:

| Case | Passes when | Fails without |
|---|---|---|
| First run, defaults, with `vm.overcommit_memory = 0` in `/etc/sysctl.conf` | Redis is active, enabled and answers; it uses the role's `dbfilename`; the file is `640 redis redis`; the last overcommit value in systemd's own sysctl listing is 1 | `items()`; the `sysctl.d` file and its name |
| The same run again | it reports `changed=0` and `failed=0` | a stable template |
| Settings changed, one a number and one a list | Redis answers on the new port with the new `save` value | the handler; number support |
| `stopped`, with a changed setting, `redis_update_kernel=no` as text and the role's sysctl file removed first | the play succeeds, Redis is not active and the sysctl file is still absent | the handler's condition; the kernel task's condition, and its handling of text |
| All output above | no `[DEPRECATION WARNING]` | |

## Rejected

- **Redis's own repository (8.12):** a key and a source to maintain, for a version nobody asked for.
  Its signing key was
  [replaced on 16 December](https://redis.io/blog/security-incident-redis-development-systems-122026/)
  after a breach.
- **Keeping `redis_ppa` as an option:** Ansible's module for PPAs is deprecated (removal in 2.25), and
  its replacement does not accept a `ppa:` name.
- **Valkey:** both systems offer it, but it has other package, service and path names.
- **Renaming the old Redis settings:** no change in behaviour, and the `*-listpack-*` names need
  Redis 7, which an older Ubuntu does not have.
- **Molecule:** a further dependency with its own configuration for what one short script does.

## Risks

- **An existing server keeps its PPA package:** the role installs with `state: present`, so it never
  replaces an installed Redis by itself. Moving such a server to the system's package is a manual step.
- **Unpinned parts move:** the images, their packages and the Python packages below the three pins. A
  break shows as a red CI run on a PR, never on a server.
- **The overcommit value is a setting of the whole machine.** `tests/run.sh` sets it to 1 on the Docker
  host it runs on, until that restarts. The README says so next to the commands.
