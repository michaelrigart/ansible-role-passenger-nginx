# Modernize the passenger-nginx role: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this
> plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** Implemented in https://github.com/michaelrigart/ansible-role-passenger-nginx/pull/1. Do not run this plan again.

**Goal:** The role installs and configures a working Nginx with Passenger on Ubuntu 24.04 and
Debian 13 with ansible-core 2.21, and CI proves it on every PR.

**Architecture:** The install test comes first and fails on today's role. Then the role is changed
until the test passes on both systems. CI runs the same script. Ansible runs outside the test
container and reaches it over SSH.

**Tech Stack:** Ansible (ansible-core 2.21), Docker with systemd, Bash, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-role-design.md`

## Global Constraints

- Targets: Ubuntu 24.04 (`noble`) and Debian 13 (`trixie`) only. New servers only.
- Versions: `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `actions/checkout` v7.0.1
  (`3d3c42e5aac5ba805825da76410c181273ba90b1`), `actions/setup-python` v7.1.0
  (`6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`). Python 3.13 on the controller. No other dependency.
- No Ansible collection: `ansible.builtin` modules only.
- Public variables keep their name and meaning, except as the spec's table says.
- No deprecation warning in any output. Lint profile `production`.
- No licence headers and no explanatory comments in code.

## Review Focus

Non-default input, one line each. All five are pinned in `tests/settings.yml` (Task 1).

1. Packages pinned with `version`, mixed with unpinned ones: the pinned version is installed, and a
   version that does not exist fails the run.
2. A custom directory that exists with mode `0700` and is listed without `mode`: stays `0700`.
3. A custom directory listed with `mode`: gets that mode.
4. A playbook that notifies the old handler name `restart_nginx`: still works.
5. `passenger_nginx_service_state: stopped` together with a changed setting: Nginx ends stopped.

---

### Task 1: Install test

**Depends on:** nothing

**Files:**
- Create: `tests/Dockerfile`, `tests/check.sh`, `tests/strict.sh`, `tests/verify.yml`,
  `tests/settings.yml`, `tests/requirements.txt`
- Modify: `tests/test.yml`, `tests/inventory`, `.gitignore`

**Interfaces:**
- Produces: `tests/check.sh <ssh-port> <private-key-file>`, exit 0 only when every check passes.
  Image build argument `BASE` (`ubuntu:24.04` or `debian:13`). `tests/requirements.txt`.

- [x] **Step 1: Test image.** `tests/Dockerfile`: `ARG BASE`, then `FROM $BASE`. Install
  `systemd systemd-sysv openssh-server python3` without recommends, enable `ssh`, create
  `/root/.ssh` with mode `0700`. `STOPSIGNAL SIGRTMIN+3`, `CMD ["/sbin/init"]`.

- [x] **Step 2: Inventory and playbook.** `tests/inventory` has one host, `target`, with
  `ansible_host=127.0.0.1 ansible_user=root ansible_python_interpreter=/usr/bin/python3`.
  `tests/test.yml` is one named play on `all`, `become: true`, with
  `role: "{{ playbook_dir | dirname }}"`, so it works in a checkout of any name.
  `tests/requirements.txt` pins the two Python packages. `.gitignore` gains `.ansible/`.

- [x] **Step 3: `tests/verify.yml`.** One play on `all`. Before it changes anything it asserts that
  `nginx -t` exits 0 and that systemd reports Nginx as `active` and `enabled`. Then it creates
  `/srv/app/public` with its parents, writes `/srv/app/config.ru` (answers 200 with the text
  `hello from passenger`) and `/etc/nginx/sites-enabled/app` (port 8080, root `/srv/app/public`,
  `passenger_enabled on;`), deletes `/etc/nginx/passenger.conf` and apt's lists of the Passenger
  repository, and applies the role with its defaults. It never restarts Nginx itself, so the site
  answers only if the role wrote that file again and its handler restarted Nginx. It installs
  `logrotate`, which a server has and the image lacks, and asserts:
  - `apt-cache policy passenger` names the Passenger repository again
  - `GET http://127.0.0.1:8080/` gives 200, the text, and an `X-Powered-By` header that contains
    `Phusion Passenger`
  - `logrotate -d /etc/logrotate.d/nginx` exits 0 and prints no line starting with `error:` or with
    `warning: /etc/logrotate.d/nginx:`, which is how it reports an unknown option
  - `passenger-config reopen-logs` exits 0

- [x] **Step 4: `tests/settings.yml`.** One play on `all` that covers the Review Focus:
  - `pre_tasks`: `package_facts`; assert `nginx-doc` is not installed; create `/srv/private` with
    mode `0700`
  - role variables: `passenger_nginx_service_state: stopped`; `passenger_nginx_apt_pkgs` with
    `nginx-doc` pinned to the installed version of `nginx-common` (same source package, so the same
    version) and the three default packages unpinned; `passenger_nginx_passenger_config` with the
    three defaults plus `passenger_friendly_error_pages off;`; `passenger_nginx_custom_directories`
    with `/srv/private` (no mode) and `/srv/shared` (mode `0750`), both `root`:`root`; both lists
    and `passenger_nginx_apt_https` hold a nested list
  - `tasks`: one task that always changes and notifies `restart_nginx`; then a block that includes
    the role's `package` tasks with `passenger_nginx_apt_pkgs` set to `nginx-doc` at version `0`,
    whose `rescue` keeps the failure message
  - `post_tasks`, which run after the handlers: assert `nginx-doc` is installed at the pinned
    version, the kept message names `nginx-doc=0`, `/srv/private` is `0700`,
    `/srv/shared` is `0750`, and systemd reports Nginx as `inactive`

- [x] **Step 5: `tests/check.sh`.** Bash with `set -euo pipefail`. It exports
  `ANSIBLE_HOST_KEY_CHECKING=False`, `ANSIBLE_PIPELINING=True` and
  `ANSIBLE_SSH_ARGS='-F none -o IdentitiesOnly=yes -o ControlMaster=auto -o ControlPersist=60s'`,
  waits for the host with `wait_for_connection` (60 seconds), then runs in this order and stops at
  the first failure:
  1. `tests/test.yml`
  2. `tests/test.yml` again; the recap must contain `changed=0`
  3. `tests/verify.yml`
  4. `tests/settings.yml`

  Each run goes through `tests/strict.sh <command>`, which fails when the command's output contains
  `[DEPRECATION WARNING]`, `[DEPRECATED]` or `DeprecationWarning`. It silences one message by its
  text, `DSA is deprecated` (spec, decision 2). The `lint` job of Task 3 uses the same script.

- [x] **Step 6: See it fail.** For each system, with a key made by `ssh-keygen` in the scratchpad:

  ```
  docker build -q --build-arg BASE=<base> -t passenger-nginx-test:<name> tests
  docker run -d --name pn-<name> --cgroupns=private --security-opt writable-cgroups=true \
    --tmpfs /run --tmpfs /run/lock --tmpfs /tmp -p 127.0.0.1:<port>:22 passenger-nginx-test:<name>
  docker cp <key>.pub pn-<name>:/root/.ssh/authorized_keys
  docker exec pn-<name> chown root:root /root/.ssh/authorized_keys
  tests/check.sh <port> <key>
  ```

  Expected: exit 1 at the first run, `The 'ansible.builtin.include' action plugin has been removed`.

- [x] **Step 7: Commit.** `Add an install test for Ubuntu 24.04 and Debian 13`

### Task 2: The role

**Depends on:** Task 1

**Files:**
- Modify: `defaults/main.yml`, `handlers/main.yml`, `meta/main.yml`, `tasks/main.yml`,
  `tasks/package.yml`, `tasks/configuration.yml`, `templates/nginx.conf.j2`

**Interfaces:**
- Consumes: `tests/check.sh`
- Produces: the variables in the spec's table, and handler `Restart nginx` with
  `listen: restart_nginx`

- [x] **Step 1: Defaults.** Exactly the values in the spec's table. The new ones:

  ```yaml
  passenger_nginx_apt_key_url: https://oss-binaries.phusionpassenger.com/auto-software-signing-gpg-key-2025.txt
  passenger_nginx_repo_uri: https://oss-binaries.phusionpassenger.com/apt/passenger
  passenger_nginx_repo_suite: "{{ ansible_facts['distribution_release'] }}"
  passenger_nginx_repo_components:
    - main
  ```

  `passenger_nginx_repo` and `passenger_nginx_pkg_version` go. `ssl_protocols TLSv1.2 TLSv1.3;`.

- [x] **Step 2: `tasks/package.yml`,** in this order:
  1. `apt`: `passenger_nginx_apt_https`, present, cache at most 3600 seconds old,
     `fail_on_autoremove: true`; one name or a list, nested or not, as `with_items` took it
  2. `deb822_repository`: `name: passenger`, `types: deb`, the three repository variables,
     `signed_by: "{{ passenger_nginx_apt_key_url }}"`, `install_python_debian: true`
  3. `apt`: refresh the package lists, `changed_when: false` (decision 3 in the spec)
  4. `apt`: pinned packages as one list of `name=version`, present
  5. `apt`: the other packages as one list, state `passenger_nginx_pkg_state`

  Tasks 4 and 5 set `fail_on_autoremove: true`, notify `Restart nginx`, and are skipped when their
  list is empty. Each builds its list from `passenger_nginx_apt_pkgs | flatten(levels=1)`, as
  `with_items` did, in a task variable: `passenger_nginx_pinned_pkgs` for the packages with a
  `version`, `passenger_nginx_unpinned_pkgs` for the others.

- [x] **Step 3: `tasks/configuration.yml`.** The four tasks stay, with full module names, mode
  `'0644'` and `loop` over the list with `flatten(levels=1)`. Custom directories get
  `mode: "{{ item.mode | default(omit) }}"`. New, before the templates: delete
  `/etc/nginx/conf.d/mod-http-passenger.conf`, notifying `Restart nginx`. The custom directories come
  first: if one fails, no changed configuration is left behind without its restart.

- [x] **Step 4: The rest.**
  - `tasks/main.yml`: two named `import_tasks` with the tags `package` and `configuration`, then the
    service task with the tag `service`
  - `handlers/main.yml`: `Restart nginx`, `listen: restart_nginx`,
    `when: passenger_nginx_service_state == 'started'`
  - `templates/nginx.conf.j2`: `items()` for `iteritems()`
  - `meta/main.yml`: `min_ansible_version: '2.21'`, platforms Ubuntu `noble` and Debian `trixie`,
    `galaxy_tags: [web, nginx, passenger]` for `categories`

- [x] **Step 5: See it pass.** Fresh containers for both systems, then `tests/check.sh`. Expected:
  exit 0 on both. Then `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and
  `ansible-lint --profile production`: both exit 0, no deprecation warning.

- [x] **Step 6: See each check fail once.** Undo one thing at a time in a throwaway copy of the
  checkout, on one system, each in a container of its own. "Fresh" starts from the test image.
  "Snapshot" starts from an image made with `docker commit` after `tests/test.yml` passed and before
  `tests/verify.yml` and `tests/settings.yml` ran, so it holds nothing those two create. Record for
  each what failed and its message.

  | Undone | Start | Must fail at |
  |---|---|---|
  | `libnginx-mod-http-passenger` in the defaults | fresh | first run or `nginx -t` |
  | the `modules-enabled` include | fresh | first run or `nginx -t` |
  | deleting the package's file | fresh | first run or `nginx -t` |
  | `ansible_facts[...]` in `repo_suite`, written as a bare `ansible_distribution_release` | snapshot | deprecation warning |
  | a fixed `passenger.conf`, by adding `# {{ now() }}` to its template | snapshot | second run, `changed=0` |
  | `passenger_nginx_service_state`, set to `stopped` in the defaults | snapshot | `is-active` |
  | `passenger_nginx_service_enabled`, set to `false` | fresh | `is-enabled` |
  | `passenger_ruby`, set to `/bin/false` | snapshot | the Rack response |
  | `daily` in the logrotate options, misspelled | snapshot | `logrotate -d` |
  | `passenger_instance_registry_dir`, set to `/srv` | snapshot | `reopen-logs` |
  | `notify` on the `passenger.conf` task | snapshot | the Rack response |
  | `when` on the handler | snapshot | Nginx not `inactive` |
  | `listen` on the handler | snapshot | handler not found |
  | `default(omit)`, changed to `default('0755')` | snapshot | `/srv/private` |
  | `mode` on custom directories, removed | snapshot | `/srv/shared` |
  | the pinned-packages task | snapshot | `nginx-doc` installed |
  | the version in the pinned list | snapshot | version `0` refused |
  | the refresh of the package lists, removed or limited to once an hour | snapshot | `apt-cache policy` |
  | `flatten` on the packages, the prerequisites and the custom directories | snapshot | `tests/settings.yml` |

  Result: all 22 were caught where the table says. Three needed a second try. The first logrotate
  check missed the misspelling, because logrotate reports it as a warning and exits 0; it is
  tightened. The first `0755` and the first once-an-hour attempt were themselves invalid.

- [x] **Step 7: Check the refusal to remove packages, by hand on Debian 13,** in containers from the
  snapshot:
  1. Build an empty package `conflict-test` 1.0 with `Conflicts: libnginx-mod-http-passenger`, in a
     local `file:` repository, add that source, run `apt-get update`, and check that
     `apt-cache policy conflict-test` shows 1.0. Run the role with it as the only package, once
     unpinned with `passenger_nginx_pkg_state: latest` and once pinned to `1.0`, so each of the
     two install tasks meets it. Both runs must fail with apt's message that removal is disabled,
     and the Passenger module must still be installed.
  2. Do the same with `fail_on_autoremove` taken out of the role. Both runs must now remove the
     module.

  Result: with the protection both runs stopped with "Packages need to be removed but remove is
  disabled" and the module stayed. Without it both runs removed the module.

- [x] **Step 8: Commit.** `Make the role work on Ubuntu 24.04 and Debian 13`

### Task 3: CI and README

**Depends on:** Task 1, Task 2

**Files:**
- Create: `.github/workflows/ci.yml`, `.ansible-lint`
- Modify: `README.md`

**Interfaces:**
- Consumes: `tests/check.sh`, `tests/requirements.txt`, build argument `BASE`, the role's variables

- [x] **Step 1: `.ansible-lint`** with `profile: production` and nothing else, unless lint rejects
  the hyphen in the role's name; then also skip that one rule (spec, expected decision 3).

- [x] **Step 2: `.github/workflows/ci.yml`.** `on: pull_request`, `permissions: contents: read`,
  runner `ubuntu-24.04`, both actions pinned by commit id with the version as a trailing comment,
  checkout with `persist-credentials: false`, Python 3.13, `pip install -r tests/requirements.txt`.
  - Job `lint`: syntax check, then `ansible-lint`. Either one fails the job on a non-zero exit or on
    `[DEPRECATION WARNING]` or `[DEPRECATED]` in its output.
  - Job `install`: matrix `ubuntu:24.04` and `debian:13`, `fail-fast: false`, `timeout-minutes: 20`.
    The commands of Task 1, Step 6, with a key made in `$RUNNER_TEMP`.

- [x] **Step 3: README.** Requirements; every variable with its meaning and default; the spec's
  table of changes; the two explanations the spec asks for (module and Nginx builds, servers that
  ran the old role); how to run the tests. `passenger_nginx_pkg_state` allows `present`, `latest`.

- [x] **Step 4: Check.** Lint and syntax check again, now including the workflow file. Compare every
  variable in `defaults/main.yml` with the README: the two lists must be equal.

- [x] **Step 5: Commit.** `Run lint and the install test on every pull request`, and
  `Document the role's variables and what changed`

## Finish

Final whole-branch review, the pre-merge review, push `feat/modernize` by name, PR against
`master`, CI green, spec and this plan set to `Implemented`.
