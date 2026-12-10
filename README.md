# TES3MP-DEPLOYMENT

[![CI](https://github.com/GHCANX/TES3MP-DEPLOYMENT/actions/workflows/ci.yml/badge.svg)](https://github.com/GHCANX/TES3MP-DEPLOYMENT/actions/workflows/ci.yml)

Deploy a [TES3MP](https://github.com/TES3MP/TES3MP) (Morrowind multiplayer) dedicated server in one command, on a Linux VPS or with Docker.

Currently pinned to **TES3MP 0.8.1**, the latest upstream release. A weekly workflow opens an issue when a newer one comes out.

## Option 1: install on a Linux server

Works on Debian 12/13, Ubuntu 22.04/24.04, Fedora, Rocky/Alma/RHEL 9 and Arch, on x86_64. A 1 GB VPS is enough for a small group.

```bash
curl -fsSL https://raw.githubusercontent.com/GHCANX/TES3MP-DEPLOYMENT/main/install.sh \
  | sudo bash -s -- --name "My Morrowind server"
```

That's it. The installer:

- installs the only runtime dependency (LuaJIT) and downloads the server build, checking its SHA-256
- creates a `tes3mp` system user and installs to `/opt/tes3mp`
- keeps your world data and config outside the server build, so upgrades never touch them
- runs the server as a hardened systemd service that restarts on crash and starts on boot
- opens UDP 25565 (and keeps SSH open) with ufw or firewalld
- schedules a daily backup, keeping the last 14

Running it again is safe. It keeps your world and only changes the settings you pass. Useful options:

| Option | Default | |
|---|---|---|
| `--name NAME` | asks, or `TES3MP server` | Name in the server browser |
| `--password PASS` | none | Server password |
| `--port PORT` | 25565 | UDP port |
| `--max-players N` | 64 | |
| `--private` | public | Hide from the public server browser |
| `--no-firewall` / `--no-service` / `--no-backups` | | Skip those parts |
| `--auto-updates` | off | Turn on automatic OS security updates |
| `--yes` | | Never prompt (for automation, cloud-init) |

See `install.sh --help` for all of them. Each also has an environment variable (`TES3MP_NAME`, `TES3MP_PASSWORD`, ...).

### Managing the server

```bash
tes3mpctl status                 # running? version, name, port, backups
sudo tes3mpctl restart           # also start / stop
tes3mpctl logs -f                # follow the log
sudo tes3mpctl config set hostname "New name" && sudo tes3mpctl restart
sudo tes3mpctl backup            # backups go to /opt/tes3mp/backups
sudo tes3mpctl restore tes3mp-20261210-090000.tar.gz
sudo tes3mpctl update            # back up, then re-run the latest installer
sudo tes3mpctl admin "Player Name"         # make a player an admin
sudo tes3mpctl script add <url-or-file>    # install a Lua mod script
sudo tes3mpctl uninstall         # remove the program, keep world data (--purge removes everything)
```

More on staff ranks and mods in [docs/mods-and-admins.md](docs/mods-and-admins.md).

| Path | What |
|---|---|
| `/opt/tes3mp/config/tes3mp-server.cfg` | Server config |
| `/opt/tes3mp/server/` | CoreScripts and world data (`server/data`) |
| `/opt/tes3mp/backups/` | Backups |
| `/opt/tes3mp/releases/<version>/` | Server builds; `current` points at the active one |

## Option 2: Docker

```bash
curl -fsSLO https://raw.githubusercontent.com/GHCANX/TES3MP-DEPLOYMENT/main/docker-compose.yml
# edit TES3MP_NAME and the other settings in docker-compose.yml, then:
docker compose up -d
```

Or without compose:

```bash
docker run -d --name tes3mp --restart unless-stopped \
  -p 25565:25565/udp -v tes3mp-data:/data \
  -e TES3MP_NAME="My Morrowind server" \
  ghcr.io/ghcanx/tes3mp-deployment:latest
```

The container backs itself up every 24 hours to `/data/backups`, and `tes3mpctl` works inside it, e.g. `docker exec tes3mp tes3mpctl admin "Player Name"`. More in [docs/docker.md](docs/docker.md).

## Hosting guides

[docs/hosting.md](docs/hosting.md) covers picking a VPS (Hetzner, DigitalOcean, Linode, Vultr, Oracle's free tier), cloud firewalls, and hosting from home.

## Players

Players need Morrowind with Tribunal and Bloodmoon, and the TES3MP 0.8.1 client from the [TES3MP releases page](https://github.com/TES3MP/TES3MP/releases). Your server shows up in the client's server browser, or they can connect directly to `<your IP>:25565`.

## Updating the pinned TES3MP version

Change `versions.env` (version, download URL, SHA-256) in a pull request. CI installs and starts the server on every supported system and builds the Docker image before it can merge. Merging to `main` publishes a new image to `ghcr.io/ghcanx/tes3mp-deployment`.

## Credits

Based on the original Debian 12 deployment script by Rowen Paredes-Morris. TES3MP is by the TES3MP team and is not affiliated with this project.
