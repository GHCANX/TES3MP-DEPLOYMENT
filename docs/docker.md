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
| `TES3MP_BACKUP_KEEP` | 14 | Backups kept by `tes3mp backup` |
| `PUID` / `PGID` | 1000 | Owner of the files in `/data` (useful with bind mounts) |

Anything else can be edited directly in `/data/config/tes3mp-server.cfg`.

## The /data volume

| Path | What |
|---|---|
| `/data/config/tes3mp-server.cfg` | Server config |
| `/data/server/` | CoreScripts and world data (`server/data`); edit scripts here to add mods |
| `/data/backups/` | Backups |

To use a folder on the host instead of a named volume, replace `tes3mp-data:/data` with `./data:/data`.

## Backups

```bash
docker exec tes3mp tes3mp backup
```

For a daily backup, add a cron job on the host:

```
0 5 * * * docker exec tes3mp tes3mp backup
```

To restore, stop the container, extract a backup over `/data`, and start it again:

```bash
docker compose stop
docker run --rm -v tes3mp-data:/data -w /data ubuntu tar -xzf /data/backups/tes3mp-YYYYMMDD-HHMMSS.tar.gz
docker compose start
```

## Upgrading

```bash
docker compose pull && docker compose up -d
```

World data and config stay in the volume. The image only ships the server build.
