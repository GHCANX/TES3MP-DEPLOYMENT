# Running TES3MP with Docker

The image is `ghcr.io/ghcanx/tes3mp-deployment`, built from this repo's `Dockerfile` on every push to `main`.

Tags: `latest`, the TES3MP version (for example `0.8.1`), and `sha-<commit>`.

## Settings

All settings are environment variables. They are applied every time the container starts, so change them in `docker-compose.yml` and run `docker compose up -d`.

| Variable | Default | |
|---|---|---|
| `TES3MP_NAME` | `TES3MP server (Docker)` | Name in the server browser |
| `TES3MP_PASSWORD` | unchanged | Set to `""` to remove a password |
| `TES3MP_PORT` | 25565 | Also change the `ports:` mapping to match |
| `TES3MP_MAX_PLAYERS` | 64 | |
| `TES3MP_MASTER` | true | `false` hides it from the public server browser |
| `TES3MP_LOG_LEVEL` | 1 | 0 verbose ... 4 fatal only |
| `TES3MP_BACKUP_INTERVAL` | 24 | Hours between automatic backups, 0 turns them off |
| `TES3MP_BACKUP_KEEP` | 14 | Backups kept |
| `PUID` / `PGID` | 1000 | Owner of the files in `/data` (useful with bind mounts) |

Anything else can be edited directly in `/data/config/tes3mp-server.cfg`.

## The /data volume

| Path | What |
|---|---|
| `/data/config/tes3mp-server.cfg` | Server config |
| `/data/server/` | CoreScripts and world data (`server/data`); edit scripts here to add mods |
| `/data/backups/` | Backups |

To use a folder on the host instead of a named volume, replace `tes3mp-data:/data` with `./data:/data`.

## Managing the server

`tes3mpctl` is in the image:

```bash
docker exec tes3mp tes3mpctl status
docker exec tes3mp tes3mpctl admin "Player Name"
docker exec tes3mp tes3mpctl script add https://github.com/<user>/<repo>/blob/main/someScript.lua
docker restart tes3mp
```

See [mods-and-admins.md](mods-and-admins.md).

## Backups

The container backs up world data, config and custom scripts every `TES3MP_BACKUP_INTERVAL` hours. For one now:

```bash
docker exec tes3mp tes3mpctl backup
docker exec tes3mp tes3mpctl backups
```

To restore, stop the server and run the restore in a one-off container:

```bash
docker compose stop
docker compose run --rm tes3mp tes3mpctl restore tes3mp-YYYYMMDD-HHMMSS.tar.gz
docker compose start
```

## Upgrading

```bash
docker compose pull && docker compose up -d
```

World data and config stay in the volume. The image only ships the server build.
