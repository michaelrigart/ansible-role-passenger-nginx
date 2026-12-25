# Standard CI for passenger-nginx

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the role runs the standard CI, loses no system or check, and is ready to publish from a tag.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md)
in `michaelrigart/ansible-role-aliases`, step 6

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

## What is special here

- Ansible runs on the host and reaches the container over SSH, so that Ansible's own packages on the
  server cannot hide one the role forgets. Nothing runs inside the container, so there is no
  `tests/cases.sh`: `tests/run.sh` does it all.
- The container keeps its options: systemd as its first process, a private and writable cgroup, `/run`,
  `/run/lock` and `/tmp` in memory, and its SSH port published on `127.0.0.1` only.
- `.ansible-lint` keeps `skip_list: [role-name]`, which the spec allows.
- `tests/strict.sh` goes. It removed one message of `cryptography` from the output and then searched for
  deprecation warnings. `cryptography==50.0.2` does not print that message, so only the search stays.

## Global constraints

- `ci.yml` and `tests/lint.sh` equal those on `origin/feat/standard-ci` of aliases, or on its `main` once
  merged. `.ansible-lint` differs only by the `skip_list`.
- Pins, exactly: `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `cryptography==50.0.2`. No other
  dependency.
- `tasks`, `handlers`, `templates` and `defaults` do not change, nor the playbooks and `Dockerfile` in
  `tests/`.
- No comments in code. Nothing in this plan pushes a tag.
- The role tests run on GitHub only, on the pull request. On this machine only checks without a container
  run: `tests/lint.sh`, shell syntax, metadata and the script's own failure paths.

## Task 1: Lint

**Depends on:** nothing

**Files:** create `tests/lint.sh`; modify `.ansible-lint`, `tests/requirements.txt`

- [x] **Step 1:** Copy `tests/lint.sh` and `.ansible-lint` from aliases, add the `skip_list`, and pin
  `cryptography`.
- [x] **Step 2:** `tests/lint.sh` exits 0. With an unknown play key in `tests/verify.yml`, which today's
  syntax check does not read, it exits non-zero. Restore it.
- [x] **Step 3:** Commit: `Lint every test playbook with the shared settings`

## Task 2: One entry point for the tests

**Depends on:** Task 1 (`tests/requirements.txt`)

**Files:** create `tests/run.sh`; delete `tests/check.sh` and `tests/strict.sh`

**Interfaces:** `tests/run.sh <image>`, on the host, exits 0 only when every check passes in a fresh
container of that image. Without an image it prints `usage: tests/run.sh <image>` and fails.

- [x] **Step 1:** Write it from the workflow's "Start a server" step and `tests/check.sh`:
  - the key, the log and SSH's `known_hosts` go in one temporary folder; the container and the image are
    both named `passenger-nginx-test-<process id>`; all of it is removed on exit, also after a failure;
  - Docker picks the free port, so two runs on one machine do not collide;
  - then as today: wait for the connection, `test.yml`, `test.yml` again with `changed=0`, `verify.yml`,
    `settings.yml`. The output of each is searched with the pattern of `tests/lint.sh`, with
    `ANSIBLE_DEPRECATION_WARNINGS=true`; a match prints `FAIL: a deprecation warning` and exits 1.
- [x] **Step 2:** `bash -n` and `shellcheck` accept it. Without an argument it prints the usage line and
  exits non-zero.
- [x] **Step 3:** With stand-ins for `docker`, `ansible` and `ansible-playbook` first on the `PATH`, so
  without a container:
  - the first run reports `changed=1` and the second `changed=0`: `PASS`, exit 0;
  - the first reports `changed=0` and the second `changed=1`: `FAIL: the second run changed something`,
    exit 1;
  - `ansible` prints `[DEPRECATION WARNING]: x` and exits 0: `FAIL: a deprecation warning`, exit 1;
  - `ansible-playbook` fails for one playbook, tried for `test.yml`, `verify.yml` and `settings.yml` in
    turn: non-zero, without `PASS`.
  Each time the script asked `docker` to remove the container and the image, and its folder is gone.
- [x] **Step 4:** Commit: `Start the role's tests with one script`

## Task 3: Workflow, metadata and README

**Depends on:** Tasks 1 and 2 (the workflow calls both scripts)

**Files:** modify `.github/workflows/ci.yml`, `meta/main.yml`, `README.md`

- [x] **Step 1:** Copy `ci.yml` from aliases. Its image list is already this role's. Compare the three
  copied files with aliases by `git hash-object`.
- [x] **Step 2:** Commit: `Run the standard CI and publish from a version tag`
- [x] **Step 3:** Add `namespace: michaelrigart` as the first key of `galaxy_info`, use
  `michaelrigart.passenger-nginx` in the README's example, and describe `tests/run.sh` under Tests.
- [x] **Step 4:** Galaxy's importer 0.4.45, in scratch, loads the role without an error. `MichaelRigart.`
  appears nowhere in `README.md`, `meta` or `tests`. `tests/lint.sh` passes.
- [x] **Step 5:** Commit: `Publish under the michaelrigart namespace`
- [x] **Step 6:** Right before Codex's review, compare the copied files with aliases again. If they
  changed, copy them again first.

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and Codex's approval

- [ ] **Step 1:** Push the branch and open the PR with the table below, on hold until aliases `v1.0.0` is
  published. `lint`, both `role` jobs and `ci` are green; `publish` is skipped. This is the only run of
  the role tests, and the PR says so.
- [ ] **Step 2:** Push one commit that expects mode `0700` instead of `0750` for `/srv/shared` in the last
  check of `tests/settings.yml`. Both `role` jobs and `ci` must turn red, not skipped, and the log of each
  `role` job must name `shared.stat.mode == '0700'` as the failed assertion. A job that fails for another
  reason proves nothing and runs again. Then put the branch back on the reviewed head with
  `--force-with-lease`, and wait for green.
- [ ] **Step 3:** The hold ends when the `publish` job of `v1.0.0` in aliases is green and the copied files
  still equal those on its `main`.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint`, profile `production`, without `role-name` | the same, plus `strict`: a warning fails too |
| No deprecation warning in lint or in any test | the same, in `tests/lint.sh` and `tests/run.sh`, without the exception for one message |
| Server with systemd and SSH in `ubuntu:24.04` and `debian:13` | `tests/run.sh`, with the same `Dockerfile` and options |
| First run of the role over SSH | `tests/run.sh`, `tests/test.yml` |
| Second run reports `changed=0` | the same |
| `tests/verify.yml`: Nginx, Passenger, apt, logrotate | the same, unchanged |
| `tests/settings.yml`: other settings, a pinned and a missing version | the same, unchanged |
| On pull requests | the same, and on pushes to `main` and version tags |
