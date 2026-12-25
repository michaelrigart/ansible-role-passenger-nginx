Ansible Passenger-Nginx Role
============================

An ansible role for installing and configuring Passenger with Nginx.

Requirements
------------

- ansible-core 2.21 or later
- A new server with Ubuntu 24.04 or Debian 13. On Debian the security repository must be enabled.

Role Variables
--------------

| Variable | Default | Meaning |
|---|---|---|
| `passenger_nginx_apt_key_url` | Phusion's 2025 key | URL of the key that signs the Passenger repository |
| `passenger_nginx_repo_uri` | `https://oss-binaries.phusionpassenger.com/apt/passenger` | address of the Passenger repository |
| `passenger_nginx_repo_suite` | the release's codename | suite of the repository |
| `passenger_nginx_repo_components` | `main` | list of components of the repository |
| `passenger_nginx_apt_https` | `ca-certificates` | list of packages needed to reach the repository |
| `passenger_nginx_apt_pkgs` | `nginx-extras`, `passenger`, `libnginx-mod-http-passenger` | list of packages, each with a `name` and optionally a `version` |
| `passenger_nginx_pkg_state` | `present` | state of the packages without a `version`: `present` or `latest` |
| `passenger_nginx_path` | `/etc/nginx` | directory of `nginx.conf` |
| `passenger_nginx_conf_path` | `/etc/nginx` | directory of `passenger.conf` |
| `passenger_nginx_service_state` | `started` | state of the service: `started` or `stopped` |
| `passenger_nginx_service_enabled` | `true` | whether the service starts on boot |
| `passenger_nginx_nginx_config` | see `defaults/main.yml` | dictionary with the full Nginx configuration, a list of lines per section |
| `passenger_nginx_passenger_config` | see `defaults/main.yml` | list with the full Passenger configuration |
| `passenger_nginx_custom_directories` | `/var/cache/nginx/tmp` | list of directories, each with `path`, `owner`, `group` and optionally `mode` |
| `passenger_nginx_logrotate_config` | see `defaults/main.yml` | list of logrotate configurations, each with `name`, `logpath` and `options` |

If you change `passenger_nginx_conf_path`, also change the `include` of `passenger.conf` in
`passenger_nginx_nginx_config`, or remove it if you choose `/etc/nginx/conf.d`, which is already
included. If you change `passenger_nginx_path`, the Nginx service must be set up to read
`nginx.conf` there; the role does not do that.

Example Playbook
----------------

```yaml
- hosts: servers
  roles:
    - role: michaelrigart.passenger-nginx
      become: true
```

Passenger and Nginx versions
----------------------------

Phusion builds the Passenger module for one exact version of the distribution's Nginx. After an
Nginx security update, an installation can fail until Phusion has rebuilt the module, and an upgrade
outside this role may remove the module. The role itself never removes a package: it fails instead.

Each build of the module also needs one exact version of `passenger`. If you pin `passenger`, pin
`libnginx-mod-http-passenger` to a build for that version too. Otherwise apt installs the newest
module and upgrades `passenger` with it. `apt-cache show libnginx-mod-http-passenger` lists the
builds and the version each one needs.

What changed for Ubuntu 24.04 and Debian 13
-------------------------------------------

| Item | Was | Is now |
|---|---|---|
| Supported | any Ubuntu and Debian | Ubuntu 24.04 and Debian 13, ansible-core 2.21 |
| `passenger_nginx_apt_pkgs` | `nginx-extras`, `passenger` | adds `libnginx-mod-http-passenger`, which now holds the Nginx module |
| `passenger_nginx_nginx_config` | | `main` includes `/etc/nginx/modules-enabled/*.conf`. Add this line if you set your own `main`: without it Nginx does not know Passenger |
| `error_log` in `passenger_nginx_nginx_config` | in `http` | in `main`. Move this line if you set your own configuration: without it Passenger has no log file |
| `passenger_nginx_passenger_config` | | adds `passenger_instance_registry_dir`, which `passenger-config` needs |
| `/etc/nginx/conf.d/mod-http-passenger.conf` | left alone | deleted, because Nginx refuses the same settings twice |
| `passenger_nginx_repo` | one `deb` line | replaced by `passenger_nginx_repo_uri`, `passenger_nginx_repo_suite` and `passenger_nginx_repo_components` |
| `passenger_nginx_apt_key_url` | old key over HTTP | Phusion's 2025 key over HTTPS |
| `passenger_nginx_apt_https` | also `apt-transport-https` | `ca-certificates` |
| `python3-debian` | not used | installed by the role, because Ansible needs it to add the repository |
| `passenger_nginx_pkg_state` | `installed` | `present`; Ansible no longer accepts `installed` |
| `passenger_nginx_pkg_version` | had no effect | removed; set `version` per package |
| `ssl_protocols` | TLS 1.0, 1.1 and 1.2 | TLS 1.2 and 1.3 |
| `passenger_nginx_custom_directories` | | accepts `mode`; without it, permissions stay as they are |
| Installing packages | could remove other packages | fails instead |
| Package lists | refreshed when over an hour old | refreshed on every run, which fails when a package source cannot be reached |
| `passenger_nginx_service_state: stopped` | Nginx ended up running | Nginx stays stopped |
| Handler | `restart_nginx` | `Restart nginx`; `restart_nginx` still works |

A server that ran an older version of this role is not supported. If you try it anyway, first delete
`/etc/apt/sources.list.d/oss_binaries_phusionpassenger_com_apt_passenger.list` and the old Phusion
key from apt's trusted keys.

Tests
-----

`tests/run.sh <image>` starts a new server in Docker, installs the role on it over SSH, checks that
Passenger answers a request, and applies the role again with other settings. The image is
`ubuntu:24.04` or `debian:13`. `tests/lint.sh` checks the playbooks and lints the role. Both need the
packages in `tests/requirements.txt`. CI runs them on every pull request, on `main` and on version
tags. A tag such as `v1.0.0` then publishes the role on Ansible Galaxy.

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
