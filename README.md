# podman-redmine-provisioner

Automated provisioning script for Redmine instances on a Podman host.

This script runs on a Linux host with **Podman** and **podman-compose**, and
generates a dedicated directory + `docker-compose.yml` for each Redmine
instance, then starts **MySQL** and **Redmine** containers.

## Features

- Interactive wizard:
  - choose Redmine image tag (e.g. `red:5.1.2`)
  - specify instance name (directory), Linux user, ports, network name, IP range
- Creates a Podman network and a per-instance `docker-compose.yml`
- Starts a temporary MySQL container, prepares DB / user / volumes
- Copies template files (`Gemfile`, `config.ru`,
  `config/additional_environment.rb`, plugins, etc.)
- Selects and copies only **required plugins** based on metadata stored
  in a separate MySQL (`db_contapp.reqplugs` / `plugins`)
- Rewrites `docker-compose.yml` for the final Redmine + MySQL stack and
  starts both containers
- (Optional) sends a notification mail and calls external HTTP APIs
  when the Redmine container comes up

> ⚠️ Host paths (`/usr/local/it_request/...` etc.) and API endpoints
> are just sample values.  
> Adjust them to your own environment before using this script.

## Requirements

- Linux host
- Podman
- podman-compose
- Shared gem directory on the host (see `GEM_DIR` in the script)
- Template files under `TEMPLATE_DIR`
  - `additional_environment.rb`
  - `Gemfile`
  - `config.ru`
  - plugin directories, etc.
- (Optional) reachable HTTP endpoints for container monitoring

## Usage

```bash
chmod +x podman_fullauto_boot-resu.sh
./podman_fullauto_boot-resu.sh
