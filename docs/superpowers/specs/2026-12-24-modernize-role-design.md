# Modernize the passenger-nginx role

**Status:** Implemented
**PR:** https://github.com/michaelrigart/ansible-role-passenger-nginx/pull/1
**Sign-off:** Michael, 2026-12-24, in the line's pane: "I follow your recommendations"
**Size:** about 250 lines of non-test code, one increment. Basis: 6 role files of 5 to 90 lines, all
touched (about 130 lines), a new workflow (about 70), lint and package pins (about 10), slack 40.

## Summary

The role stops at its first task on current Ansible. Parsed, it would still install Nginx without
Passenger. This change makes it work on Ubuntu 24.04 and Debian 13 with ansible-core 2.21, and adds
CI that proves it. You sign:

1. New servers only. The README lists the old files to delete on a server that ran the role before.
2. The changes to the role's variables and defaults in "What users of the role notice".
3. CI that runs syntax check, lint and a real install on both systems for every PR.
4. Four CI-only dependencies, under Dependencies. The role itself gets none.

## Mandate

- **Goal.** The role installs and configures a working Nginx with Passenger on Ubuntu 24.04 and
  Debian 13, using ansible-core 2.21.
- **Done when.**
  1. On a clean install of each system the role runs without errors, `nginx -t` passes, a Rack app
     answers 200 with a Passenger header, and a second run reports `changed=0`.
  2. `ansible-playbook --syntax-check` and `ansible-lint` (profile `production`) pass, and neither
     they nor the two role runs print a deprecation warning.
  3. A GitHub Actions workflow runs 1 and 2 on every PR.
  4. The README names every variable, default and behaviour that changed.
- **May touch.** This repository, on `feat/modernize`; never `master`. Throwaway Docker containers
  and images on hercules, which install from Phusion's, Ubuntu's and Debian's package servers.
- **Increments.** One.
- **Dependencies.** CI only, each looked up at its registry and the intended project:
  - `ansible-core` 2.21.7, https://pypi.org/project/ansible-core/ (2026-11-30)
  - `ansible-lint` 26.11.1, https://pypi.org/project/ansible-lint/ (2026-11-25)
  - `actions/checkout` v7.0.1, https://github.com/actions/checkout/releases (2026-07-20)
  - `actions/setup-python` v7.1.0, https://github.com/actions/setup-python/releases (2026-10-22)
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. Phusion is behind on a rebuild, so an install job is red for a reason outside the branch: I
     leave the test as it is, rerun it within the CI hour, and name it in the PR if it stays red.
  2. The systemd container does not start unprivileged on GitHub's runner: I use `--privileged`
     there, on that throwaway machine only.
  3. Lint rejects the hyphen in the role's Galaxy name: I skip that one rule and keep the name.
  4. GitHub Actions turns out to be off for the repository: I park switching it on for you.

## What is wrong today

Checked on 2026-12-24 with ansible-core 2.21 and in containers of both systems.

- `include` was removed, so nothing parses. `apt_key`, `apt_repository`, `state: installed` and the
  template's `iteritems()` are the next failures or deprecations. Lint reports 34 failures.
- `nginx-extras` plus `passenger` no longer contains the Nginx module. `nginx -t` fails with
  `unknown directive "passenger_root"`. The module is in `libnginx-mod-http-passenger`.
- That package loads the module through `/etc/nginx/modules-enabled/`, which the role's `nginx.conf`
  does not include.
- It also ships `/etc/nginx/conf.d/mod-http-passenger.conf` with the settings the role writes to
  `passenger.conf`. Nginx then fails with `"passenger_root" directive is duplicate`.
- `apt-key` is gone from Debian 13, and Phusion signs with a new key since September 2025.

With the module package, the include, and the duplicate file removed, Passenger 6.3.0 served a Rack
app on both systems under systemd.

## Design

**Packages (`tasks/package.yml`).**
1. Install `passenger_nginx_apt_https`.
2. Add the repository with `deb822_repository`, which also stores the signing key and limits it to
   this repository. `install_python_debian: true` covers the library the module needs.
3. Refresh the apt cache: always when the repository changed, otherwise when it is over an hour old.
4. Install the packages in at most two transactions, pinned ones (`version` set) and the rest, both
   with `fail_on_autoremove` (apt's `--no-remove`). When Phusion is behind and the state is
   `latest`, the run then fails with apt's message; without it, apt could remove the module to
   upgrade Nginx.

**Configuration (`tasks/configuration.yml`).** The role keeps writing `nginx.conf` and
`passenger.conf` where it does now. It deletes `/etc/nginx/conf.d/mod-http-passenger.conf`, a fixed
path because the package always puts it there, whatever `passenger_nginx_path` says. That file is a
dpkg conffile, and a reinstall in both containers did not bring it back. Logrotate keeps its
content: both of its commands still exist.

**Service.** The restart handler runs only when `passenger_nginx_service_state` is `started`. Today
it starts Nginx again at the end of a run that asked for `stopped`.

**Everything else.** `import_tasks` with the same `package`, `configuration` and `service` tags,
full module names, `loop`, quoted modes, `ansible_facts`, and valid Galaxy metadata.

### What users of the role notice

The README carries this list.

| Item | Was | Becomes | Why |
|---|---|---|---|
| `passenger_nginx_apt_pkgs` | two packages | adds `libnginx-mod-http-passenger` | module moved |
| `passenger_nginx_nginx_config`, `main` | no module include | adds `include /etc/nginx/modules-enabled/*.conf;` | module is not loaded without it; a playbook with its own `main` must add the line |
| `passenger_nginx_passenger_config` | root and ruby | adds `passenger_instance_registry_dir /var/run/passenger-instreg;` | was in the deleted package file; `passenger-config` looks there |
| `/etc/nginx/conf.d/mod-http-passenger.conf` | left alone | deleted | duplicate settings stop Nginx |
| `passenger_nginx_repo` | one `deb …` line | `passenger_nginx_repo_uri`, `_repo_suite`, `_repo_components` | the module for the one-line form is deprecated |
| `passenger_nginx_apt_key_url` | old key over HTTP | Phusion's 2025 key over HTTPS | Phusion signs with this key now |
| `passenger_nginx_apt_https` | two packages | `ca-certificates` | apt has HTTPS built in |
| `passenger_nginx_pkg_state` | `installed` | `present` | value was removed |
| `passenger_nginx_pkg_version` | documented, read by nothing | removed | set `version` per package, as now |
| `ssl_protocols` | TLS 1.0 to 1.2 | TLS 1.2 and 1.3 | OpenSSL 3 refuses the old two by default |
| `passenger_nginx_custom_directories` | no mode | optional `mode`; without it permissions stay as they are | lint |
| Package installation | may remove other packages | fails instead | protects the module from an Nginx upgrade |
| Handler name | `restart_nginx` | `Restart nginx`, still answers to `restart_nginx` | lint |
| `passenger_nginx_service_state: stopped` | Nginx ends up running | Nginx stays stopped | bug: the setting did not work |
| Supported | any | Ubuntu 24.04, Debian 13, ansible-core 2.21 | what CI tests |

The README also explains two things:

- **Module and Nginx builds.** Phusion ties the module to one exact Nginx build. After an Nginx
  security update, installs can fail until Phusion rebuilds, and an upgrade may remove the module.
  On Debian the security repository must be enabled.
- **Servers that ran the old role.** Delete
  `/etc/apt/sources.list.d/oss_binaries_phusionpassenger_com_apt_passenger.list` and the old
  Phusion key in apt's trusted keys. This path is not tested.

## CI and tests

`.github/workflows/ci.yml` runs on `pull_request` with read-only permissions. Actions are pinned by
commit id, Python packages in `tests/requirements.txt`.

- **Job `lint`:** syntax check of `tests/test.yml`, then `ansible-lint`. Fails on any deprecation
  warning in the output.
- **Job `install`,** once for `ubuntu:24.04` and once for `debian:13`:
  1. Build `tests/Dockerfile` (systemd, SSH server, Python) and start it. systemd matters: it
     creates Passenger's runtime directory, and without that Passenger does not start.
  2. Run `tests/test.yml` over SSH with a key made for the run. It must pass without a deprecation
     warning.
  3. Run it again. It must report `changed=0`.
  4. Run `tests/verify.yml`: `nginx -t`; the service is active and enabled; a small Rack app
     answers 200 with `X-Powered-By: Phusion Passenger`; `logrotate -d` accepts the role's file;
     `passenger-config reopen-logs` succeeds.
  5. Run the role with the service state `stopped` and one changed setting. Nginx must end stopped.

The same commands run on this Mac before the PR. Each check must be seen failing once: for example,
without the module package, without the `modules-enabled` line, and with the package file kept.
The refusal to remove packages is checked once by hand on Debian 13, with a test package that
conflicts with the module. (Corrected during the build: apt refuses Debian's older Nginx build with
or without the protection, so that build shows nothing.)

## Alternatives rejected

- **Let the package file hold the Passenger settings** and drop the role's `passenger.conf`. It
  ends `passenger_nginx_passenger_config`, and playbooks that include `passenger.conf` break.
- **Keep `passenger_nginx_repo` and parse the line.** Parsing code for one variable that none
  of the owner's playbooks sets.
- **Upgrade old servers in place.** Extra cleanup tasks and a third test, for servers nobody named.
- **Molecule, or the `community.docker` connection.** One more dependency for what SSH does.
- **Ansible inside the test container.** The role is used over SSH, and Ansible's own packages on the
  server could hide one that the role forgets.

## Risks

| Risk | How it is caught |
|---|---|
| Phusion lags behind an Nginx update | the install job fails; the README explains it |
| The role passes in a container and fails on a real server | systemd and SSH in the test; not covered: a firewall, or another web server on port 80 |
| Phusion rotates its key again | the install job fails when adding the repository or installing |
| CI is amd64, this Mac is arm64 | the install runs on both, locally and in CI |

## Decisions made without you

1. **`error_log` moves from `http` to `main` in the default `passenger_nginx_nginx_config`.**
   - What came up: the install test failed at `passenger-config reopen-logs` with "Phusion
     Passenger(R) was not configured with a log file". Passenger takes its log file from the
     top-level `error_log`. The role sets it only in `http`, and on both systems Nginx is now built
     with `--error-log-path=stderr`. Passenger therefore logs `no Phusion Passenger(R) log file
     configured, discarding log output`, and its log, errors from starting an app included, is lost.
   - Options: move the line to `main`, as the `nginx.conf` of both systems has it; or keep it in
     `http` and add `passenger_log_file` to the Passenger settings.
   - Taken: move it. It is one line, `http` inherits it, and Nginx's own errors land in the same
     file as before. Tried in a container of both systems: `reopen-logs` then succeeds.
   - The README's table gets a row for it. A playbook with its own `passenger_nginx_nginx_config`
     needs the same change.
   - To reverse: move the line back in `defaults/main.yml` and drop the README row. The install test
     then fails.
2. **One upstream deprecation message is silenced by name; every other one fails CI.**
   - What came up: ansible-core 2.21.7 itself makes Python print
     `CryptographyDeprecationWarning: DSA is deprecated` on every command, also for an empty
     playbook. Nothing in the role causes it. Left alone, done-when 2 cannot be met.
   - Options: silence exactly this message; ignore all warnings that are not Ansible's own; or pin
     an older `cryptography`, a dependency the mandate does not name.
   - Taken: `tests/strict.sh` drops the lines with exactly this message from the output. It fails on
     `[DEPRECATION WARNING]`, `[DEPRECATED]` and any other Python `DeprecationWarning`. A Python
     warning filter does not work here: `ansible-lint` resets those.
   - To reverse: take the `sed` filter out of `tests/strict.sh`. CI then fails until ansible-core or
     `cryptography` changes.
3. **The package lists are refreshed on every run, once, after the repository is added.**
   - What came up: the design refreshes them only when the repository changed in the same run, or when
     they are over an hour old. If a first run stops between adding the repository and refreshing
     (an outage at Phusion, a firewall), a second run within the hour finds the repository unchanged
     and the lists recent, skips the refresh, and fails with
     `No package matching 'libnginx-mod-http-passenger' is available`. The old module did not have
     this problem: it refreshed by itself and undid the change on failure.
   - Options: refresh on every run; keep the rule and undo the repository on failure; or leave it.
   - Taken: one refresh task between adding the repository and installing, which never reports a
     change. This replaces step 3 of the Packages design. The cost is one `apt-get update` per run,
     and a run fails when one of the server's package sources cannot be reached. The README's table
     gets a row for it.
   - To reverse: give that task `cache_valid_time`, 0 when the repository task changed and 3600
     otherwise, and drop the README row.
