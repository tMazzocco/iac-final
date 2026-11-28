# IaC tools container

One Docker image with everything needed to run the project. No tool to install on the host except Docker.

## Content

| Tool | Version |
|---|---|
| Base image | `python:3.13-slim-bookworm` (Debian 12) |
| Python | 3.13 |
| Terraform | 1.17.2 |
| tflint | 0.66.0 |
| AWS CLI | 2.42.1 |
| ansible-core | 2.22.0 |
| ansible-lint | 26.11.0 |
| boto3 | 1.44.9 |
| Session Manager plugin | latest at build time (`SSM_PLUGIN_VERSION` to pin) |
| Ansible collections | `amazon.aws`, `community.aws`, `community.general`, `ansible.posix` (latest at build time) |
| Utilities | git, openssh-client, jq, make, curl, unzip |

Versions are set as `ARG` at the top of the `Dockerfile`.

The container runs as the non-root user `iac`, with all Linux capabilities dropped.

## Prerequisites

1. Docker Desktop (Windows / macOS) or Docker Engine + Compose (Linux).
2. The `~/.aws` folder with your credentials (one-time setup below).

`~/.aws` must exist **before** the first run, otherwise Docker creates an empty folder in its place.

No SSH key is needed: the VMs are reached through Session Manager, see [access-architecture.md](access-architecture.md).

## First setup (once)

Run from the project folder.

**Windows (PowerShell)**

```powershell
New-Item -ItemType Directory -Force "$HOME\.aws" | Out-Null
docker compose build
docker run --rm -it -v "${HOME}\.aws:/home/iac/.aws" iac-tools aws configure
```

**Linux / macOS**

```bash
mkdir -p ~/.aws
docker compose build
docker run --rm -it -v ~/.aws:/home/iac/.aws iac-tools aws configure
```

## Usage

The container stays running in the background; commands run inside it with `exec`.

```bash
docker compose up -d                              # start (once per session)
docker compose exec iac bash                      # interactive shell
docker compose exec iac terraform plan            # single command
docker compose exec iac ansible-playbook site.yml
docker compose down                               # stop
```

- Mounted files (project, AWS) are live: host edits are visible immediately, no restart needed.
- Restart (`down` then `up -d`) only after changing a mount or `AWS_PROFILE`.
- After changing the `Dockerfile`: `docker compose up -d --build`.
- Anything written outside `/work` is lost on `down`.

## Mounts

| Host | Container | Mode |
|---|---|---|
| project folder | `/work` | read/write |
| `~/.aws` | `/home/iac/.aws` | read-only |

## Options

| Variable | Default | Purpose |
|---|---|---|
| `AWS_PROFILE` | `default` | Use another AWS profile |
