# opencode-batteries-included

The official [OpenCode](https://opencode.ai) image with git, Python, Node, a C build toolchain and `mise` added. Two named volumes hold your data: `opencode-home` at `/root` and `opencode-workspace` at `/workspace`.

## Contents

- [Quick start](#quick-start)
  - [Before you start](#before-you-start)
  - [(a) Docker](#a-docker)
  - [(b) Docker Compose](#b-docker-compose)
  - [Choose who can reach the web UI](#choose-who-can-reach-the-web-ui)
- [Data and backups](#data-and-backups)
- [Authentication](#authentication)
- [Tags](#tags)
- [Build it yourself](#build-it-yourself)
- [Updates](#updates)
- [Limits](#limits)
- [What's added](#whats-added)
- [License](#license)

## Quick start

Pick one. Docker is the shortest setup and leaves the container filesystem writable. Docker Compose makes the filesystem read-only, keeps `/tmp` writable, removes extra permissions, adds CPU/memory/log caps, and includes a health check.

### Before you start

You need Docker. Docker Compose is included with Docker Desktop and recent Docker Engine.

Create `.env` in the directory where you will run Docker:

```
OPENCODE_PASSWORD=change-me
```

Replace `change-me` with your own password. The web UI username is always `opencode`; the password is the one in `.env`. Never commit `.env`. Avoid quotes, `$`, and inline `# comments` in `.env`, because Docker Compose parses them while `docker run --env-file` reads every character literally.

Both setups use two volumes:

| Volume | Mount | Holds |
| --- | --- | --- |
| `opencode-home` | `/root` | auth, sessions, config, caches, global packages |
| `opencode-workspace` | `/workspace` | cloned repos |

The examples bind `127.0.0.1`. If you need remote access, read [Choose who can reach the web UI](#choose-who-can-reach-the-web-ui) first.

### (a) Docker

Create the volumes once:

```bash
docker volume create opencode-home
docker volume create opencode-workspace
```

Start the container:

The command is split across lines so it is easier to read. Paste the block as is into bash, zsh, or WSL. In Git Bash, prefix `docker run` commands containing container paths (like `-w /workspace` or `-v ...:/backup`) with `MSYS_NO_PATHCONV=1` so Git Bash does not rewrite them into Windows paths. In PowerShell, replace each trailing `\` with a backtick (`` ` ``).

```bash
docker run -d \
  --name opencode \
  --init \
  --restart unless-stopped \
  -p 127.0.0.1:49374:49374 \
  --env-file .env \
  -v opencode-home:/root \
  -v opencode-workspace:/workspace \
  -w /workspace \
  ghcr.io/greythx/opencode-batteries-included:2.7.0 \
  serve --hostname 0.0.0.0 --port 49374
```

Open http://127.0.0.1:49374 and log in as `opencode`. Use `127.0.0.1` instead of `localhost` if a client tries IPv6 (`::1`) first and fails to connect. If it exits, `docker logs opencode` shows why.

To stop it, run `docker stop opencode`. To remove it, run `docker rm -f opencode`. The volumes stay.

### (b) Docker Compose

Save [`compose.yaml`](compose.yaml) next to `.env`. It runs the container with a read-only filesystem, a writable `/tmp`, and no extra permissions.

Start it:

```bash
docker compose up -d
```

Open the same URL and log in. If it fails, `docker compose logs` shows why.

The image is smoke tested with a read-only filesystem and no extra permissions.

To stop it, run `docker compose down`; add `-v` only when you want to delete the volumes.

### Choose who can reach the web UI

The `-p` flag, or `ports` in Compose, is the front door. It decides who can connect.

`127.0.0.1:49374:49374` has three parts: the address on your computer, the port on your computer, and the port inside the container. The address is the part that decides who gets in.

| You want | Use | What happens |
| --- | --- | --- |
| Only this computer | `127.0.0.1:49374:49374` | Other devices cannot connect. This is the safe default. |
| Other devices on your network | `0.0.0.0:49374:49374` | Any device that can reach this computer can open the page. |
| Remote access without opening the port | Keep `127.0.0.1:49374:49374` and connect through an SSH tunnel or Tailscale Serve | The private connection carries the traffic; the port stays closed to the network. |

In Compose, the same value goes under `ports`.

With `0.0.0.0`, the password crosses the network in plain text unless you add HTTPS. Use it only on a network you trust. On Linux, Docker can bypass the host firewall, so do not rely on firewall rules alone to protect a published port. OpenCode also supports `opencode pair --remote` (OpenTunnel) and `--cors` for other web origins.

The `--hostname 0.0.0.0` in the start command is for the server inside the container. The address in front of `-p` decides who can reach it from outside.

## Data and backups

The home volume also holds anything installed under `/root/.local`: global npm packages and `pip install --user` packages. The workspace volume holds clones.

Keeping the workspace separate means you can reset repos without touching auth or config, and the home volume stays small enough to back up often. If a tool insists on finding projects under your home directory, add a symlink once: `ln -s /workspace /root/workspace`. The link lives on the home volume, so it survives.

A plain `pip install` writes to the system directories. Under Compose those are read-only; under Docker they vanish when you remove the container. Use `pip install --user` or a venv (an isolated Python folder for one project) in `/workspace` to keep the packages.

To edit a host repo directly, bind mount it over `/workspace` instead of using the workspace volume. In Git Bash (with `MSYS_NO_PATHCONV=1`) or on macOS and Linux: `-v ~/src/my-repo:/workspace`. In PowerShell: `-v "$env:USERPROFILE\src\my-repo:/workspace"`. The container runs as root, so files it writes are root-owned on the host. Under Compose, `cap_drop: [ALL]` also removes `DAC_OVERRIDE`, so on Linux a bind-mounted repo owned by a non-root user cannot be edited unless you add `cap_add: [DAC_OVERRIDE]` (or use plain Docker).

Stop the container before backing up, because OpenCode keeps a live SQLite database (`opencode.db`) under `/root/.local/share/opencode` and copying it while running can corrupt it. Compose names the volumes `<project>_opencode-home` and `<project>_opencode-workspace`; the plain Docker command uses the bare names. The examples below use the Compose names, so drop the `myproject_` prefix if you used the plain Docker command. Substitute your project name:

```bash
docker compose stop
docker run --rm -v myproject_opencode-home:/data -v "$PWD":/backup alpine:3.25 tar -czf /backup/opencode-home.tgz -C /data .
docker run --rm -v myproject_opencode-workspace:/data -v "$PWD":/backup alpine:3.25 tar -czf /backup/opencode-workspace.tgz -C /data .
docker compose start
```

To restore, stop the container and unpack with `tar --no-same-owner -xzf /backup/opencode-home.tgz -C /data` (use `--no-same-owner` when restoring inside a `cap_drop: [ALL]` container). Keep `.tgz` backups out of git.

`docker compose down -v` deletes both volumes, including any unpushed work in `/workspace`, so keep a copy of the home volume if it holds credentials you cannot recreate. An empty `/workspace` is fine; worktree warnings are not errors. Docker only copies seeded config files from the image into a new empty volume, so upgrading an existing volume keeps whatever files it already has.

## Authentication

The web UI asks for a password. The username is always `opencode`; the password is `OPENCODE_PASSWORD`. Set `OPENCODE_PASSWORD` so you know it — if omitted on plain `opencode serve`, OpenCode generates a random password instead of turning authentication off.

In OpenCode 2.6.0+, `opencode_session` cookies are no longer issued or accepted. `GET /auth/connect/:code` redirects browsers to `/#pair=<code>`. API clients redeem pairing links by sending a non-HTML `Accept` header (such as `Accept: application/json`) and pass the token via `Authorization: Basic` (with username `opencode`). Paired tokens do not expire on their own; changing `OPENCODE_PASSWORD` revokes them. Note: upstream `opencode serve` currently leaves `OPENCODE_PASSWORD` in the environment inherited by agent shell subprocesses, so commands run inside the container can read it.

`/api/info` is the health endpoint. It uses HTTP Basic authentication: username `opencode`, password `OPENCODE_PASSWORD`. A correct pair returns JSON with the version and PID; a wrong password returns `401` (`503` while starting/stopping, `500` if boot failed). Most `/api/*` routes require credentials (aside from narrow signed-ticket exceptions for WebSocket PTY, file-read, and browser-tunnel routes); without credentials, pages render while API calls return `401`. Paths such as `/global/health` return the app page, not a health response. The Compose health check calls `/api/info` with the password, so it tests the API, not just the listening port.

`gh auth login` and `git config` are not preconfigured; the agent runs them when needed.

`opencode serve --service` ignores `OPENCODE_PASSWORD` and writes its own secret to `~/.config/opencode/service.json` (plus runtime registration data to `~/.local/state/opencode/service.json`). Use plain `serve` unless you want that. Inside the container, pass `--server http://127.0.0.1:49374` to `opencode api`; without it, a second background service starts inside the container.

## Tags

Each OpenCode release gets a rebuild, so `2.7.0` means OpenCode 2.7.0 with the tooling from that build. `2.7`, `2` and `latest` point at the newest build of their line and move as releases land. A full version tag such as `2.6.7` only changes when the image is rebuilt — for example after a Dockerfile fix or the monthly base-image refresh. Deploy a full version tag, or pin by digest (the image's `@sha256:...` fingerprint) if you need the exact same bytes every time.

No automated retention or pruning runs in CI; untagged GHCR manifests are pruned by hand.

To upgrade, change the tag in `compose.yaml` or the `docker run` command, then pull and recreate. With Compose:

```bash
docker compose pull
docker compose up -d
```

The volumes stay.

## Build it yourself

Build the image:

```bash
docker build --build-arg OPENCODE_VERSION=2.7.0 -t opencode-batteries-included .
```

Then check that the tools run:

```bash
docker run --rm --entrypoint sh opencode-batteries-included -c '
  set -eu
  opencode --version
  git --version
  git lfs version
  ssh -V 2>&1
  gh --version
  bash --version | head -n1
  python3 --version
  pip --version
  node --version
  npm --version
  npx --version
  uv --version
  uvx --version
  sqlite3 --version
  fd --version
  mise --version
  tzdata_check=$(python3 -c "from zoneinfo import ZoneInfo; ZoneInfo(\"Etc/UTC\"); print(\"ok\")")
  echo "tzdata_check=${tzdata_check}"
  pkg-config --version
  cmake --version | head -n1
  gcc --version | head -n1
  openssl version
'
```

`2.7.0` is an example; check https://github.com/anomalyco/opencode/releases first. The `OPENCODE_VERSION` default in the Dockerfile tracks the current stable version, and CI passes the real version on every build.

## Updates

The workflow checks every six hours for the newest stable release, waits for the matching upstream image, and skips a build when that version is already published. On the first of each month (`37 5 1 * *` UTC), it forces a rebuild so Alpine base-image patches land even without a new OpenCode release (and refreshes the `keepalive` branch if the repo has been quiet for 45 days). A Dockerfile change rebuilds the current version and moves the alias tags. Workflow edits are checked by pull requests and do not trigger a publish.

Builds are amd64 and arm64; arm64 runs Alpine package triggers under QEMU. The image is smoke tested before anything is pushed, and nothing publishes if the smoke test fails. A manual run accepts `2.7.0` or `v2.7.0` and rejects anything else. Pull requests get the same build and smoke test, without publishing.

## Limits

- Runs as root, same as upstream.
- Since OpenCode 2.6.4, the web UI supports Safari and iOS 17.4+, Firefox 112+, and Chrome/Edge 114+ (2.6.0–2.6.3 briefly required newer JSPI-capable browsers).
- Compose caps the container at 8 GB of memory, 4 CPUs, 1 GB `/dev/shm` (headroom for agent-spawned browsers or multiprocessing), 4,096 PIDs, `nofile` 65,536, and rotated `json-file` logs (`10m` × `3`). On Docker Desktop (which defaults VM RAM to 50% of host RAM), `mem_limit: 8g` may equal or exceed VM RAM on laptops with 16 GB or less. Rootless Docker or hosts with hard `nofile` limits below 65,536 need host limits raised or `ulimits` lowered.
- About 1.2–1.5 GB uncompressed. The compiler, two runtimes, `mise`, and the GNU userland are most of it.
- With Docker Compose, the container filesystem is read-only, so `apk` cannot install packages. Use plain Docker if you need a writable filesystem, put tools in the Dockerfile, or use `uvx` and `npx`.
- `npm` 12 (Alpine 3.25) disables dependency install scripts, git dependencies, and remote tarball dependencies by default (`allow-scripts`, `allow-git`, `allow-remote`). For project installs that need native compilation, add `"allowScripts": { "<pkg>@<version>": true }` in `package.json` (or run `npm approve-scripts <pkg>`).
- `pip` is included because many install instructions still use it. `uv` is there when you want speed.
- `mise` ships without runtimes. `mise x -- <tool>` fetches and runs anything in its registry; downloads land under `/root/.local/share/mise` on the home volume. On Alpine 3.25, `mise` adds about 118 MB on `x86_64` (107 MB on `arm64`).
- Node's `Intl` is English-only; `icu-data-full` is not installed.
- `cmake` is Alpine's 4.x. Projects that need 3.x cannot build here without another toolchain.
- Untagged GHCR manifests are pruned by hand after each republish.
- `linux/amd64` and `linux/arm64` only, because upstream publishes nothing else.

## What's added

| Added | Why |
| --- | --- |
| `git`, `openssh-client`, `git-lfs`, `github-cli` | clones, commits, worktrees, `git@` remotes, issues, PRs |
| `bash`, `coreutils`, GNU `grep`/`sed`/`gawk`/`findutils`/`tar`/`gzip`, `xz`, `zip` | a shell and the core CLI/archive tools scripts expect |
| `fd`, `diffutils`, `unzip`, `zstd`, `file` | file search, `diff -u`, archives, mimetype detection |
| `python3`, `pip`, `python3-dev`, `uv` | Python work; `uvx` runs tools without installing them |
| `nodejs`, `npm`, `nodejs-dev` | JavaScript and TypeScript; headers for node-gyp |
| `mise` | tools outside npm and PyPI (Rust, Go, GitHub-release CLIs) |
| `build-base`, `cmake`, `pkgconf`, `autoconf`, `automake`, `libtool`, `linux-headers` | native addons and source builds |
| `libffi-dev`, `openssl-dev`, `zlib-dev` | FFI, TLS/crypto, and compression headers for C extensions |
| `sqlite`, `tzdata` | SQL shell and timezone data |
| `curl`, `jq`, `ca-certificates`, `openssl` | HTTP, JSON and TLS |

`nodejs-dev` is the header package for the installed Node, not a second runtime. Its own files are about 1.4 MB, but on Alpine 3.25 it also pulls `nodejs-libs`, adding about 56 MB total on `x86_64` (53 MB on `arm64`). Alpine builds Node with `use_prefix_to_find_headers`, so node-gyp finds `/usr/include/node` without downloading anything; native addons build with a read-only filesystem and no extra permissions.

The base image, root user, `/root` paths and `opencode` entrypoint come from upstream. On top of that, the image:

- sets `HOME=/root`, `PATH` (with `/root/.local/bin` prepended), `SHELL=/bin/bash`, the npm prefix and config path (`npm_config_prefix`, `npm_config_userconfig`), and `GIT_CONFIG_GLOBAL=/root/.config/gitconfig` (which replaces `~/.gitconfig` and `~/.config/git/config`)
- sets `GIT_SSH_COMMAND="ssh -o StrictHostKeyChecking=accept-new"` (trust-on-first-use; overrides `core.sshCommand` and `StrictHostKeyChecking` in `~/.ssh/config`)
- sets `UV_LINK_MODE=copy`, `PIP_BREAK_SYSTEM_PACKAGES=1` (needed even for `pip install --user` on Alpine 3.25, though it also bypasses PEP 668 for bare `pip install`), and `OPENCODE_DISABLE_AUTOUPDATE=1`
- creates `/root/.config/gitconfig`, `/root/.config/npmrc` (`0600`), and `/root/.ssh` (`0700`)

A new named volume is filled from the image, so it starts with those files. The image has no CMD or WORKDIR; the commands above pass them.

## License

MIT.
