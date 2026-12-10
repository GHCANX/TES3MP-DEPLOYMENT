#!/usr/bin/env bash
# Container entrypoint for the TES3MP image.
#   tes3mp server   (default) seed /data, apply TES3MP_* settings, run the server
#   tes3mp backup   same as: tes3mpctl backup
#   tes3mp shell    open a shell
#   anything else   run as a command, e.g. tes3mpctl admin NAME
set -Eeuo pipefail
# Backups and the config hold the server password: keep them private.
umask 027

APP=/opt/tes3mp
DATA=/data
CFG="$DATA/config/tes3mp-server.cfg"
PUID="${PUID:-1000}"
PGID="${PGID:-1000}"
BACKUP_HOURS="${TES3MP_BACKUP_INTERVAL:-24}"

log() { printf '[entrypoint] %s\n' "$*"; }

# set_cfg <section> <key> <value>: set key in [section], adding it if missing.
set_cfg() {
  K="$2" V="$3" S="$1" awk '
    BEGIN { s = ENVIRON["S"]; k = ENVIRON["K"]; v = ENVIRON["V"] }
    /^\[.*\]/ { if (insec && !done) { print k " = " v; done = 1 } insec = ($0 == "[" s "]") }
    insec && !done && $0 ~ "^[[:space:]]*" k "[[:space:]]*=" { print k " = " v; done = 1; next }
    { print }
    END { if (!done) { if (!insec) print "[" s "]"; print k " = " v } }
  ' "$CFG" > "$CFG.tmp" && cat "$CFG.tmp" > "$CFG" && rm -f "$CFG.tmp"
}

as_user() {
  if [[ $EUID -eq 0 ]]; then
    exec setpriv --reuid="$PUID" --regid="$PGID" --clear-groups env HOME="$DATA/home" "$@"
  fi
  exec env HOME="$DATA/home" "$@"
}

prepare() {
  mkdir -p "$DATA"/{config,home,backups}
  if [[ ! -d "$DATA/server" ]]; then
    log "first start: copying CoreScripts and empty world to $DATA/server"
    cp -a "$APP/server" "$DATA/server"
  fi
  if [[ ! -f "$CFG" ]]; then
    cp "$APP/default.cfg" "$CFG"
    : "${TES3MP_NAME:=TES3MP server (Docker)}"
  fi
  set_cfg Plugins home "$DATA/server"
  [[ -z "${TES3MP_NAME:-}" ]]        || set_cfg General hostname "$TES3MP_NAME"
  [[ -z "${TES3MP_PORT:-}" ]]        || set_cfg General port "$TES3MP_PORT"
  [[ -z "${TES3MP_MAX_PLAYERS:-}" ]] || set_cfg General maximumPlayers "$TES3MP_MAX_PLAYERS"
  [[ -z "${TES3MP_LOG_LEVEL:-}" ]]   || set_cfg General logLevel "$TES3MP_LOG_LEVEL"
  [[ -z "${TES3MP_MASTER:-}" ]]      || set_cfg MasterServer enabled "$TES3MP_MASTER"
  [[ -z "${TES3MP_PASSWORD+x}" ]]    || set_cfg General password "$TES3MP_PASSWORD"
  if [[ $EUID -eq 0 && "$(stat -c %u:%g "$DATA/server")" != "$PUID:$PGID" ]]; then
    log "setting ownership of $DATA to $PUID:$PGID"
    chown -R "$PUID:$PGID" "$DATA"
  fi
  if [[ $EUID -eq 0 ]]; then chown "$PUID:$PGID" "$DATA"/{config,home,backups} "$CFG"; fi
}

# Back up every TES3MP_BACKUP_INTERVAL hours while the server runs (0 turns it off).
start_backup_loop() {
  [[ "$BACKUP_HOURS" =~ ^[0-9]+$ && "$BACKUP_HOURS" -gt 0 ]] || return 0
  log "automatic backups every $BACKUP_HOURS h to $DATA/backups (keeping ${TES3MP_BACKUP_KEEP:-14})"
  (
    while sleep "$((BACKUP_HOURS * 3600))"; do
      tes3mpctl backup | sed 's/^/[backup] /' || log "backup failed"
    done
  ) &
}

case "${1:-server}" in
  server)
    prepare
    log "starting TES3MP $(cat "$APP/VERSION") as '$(awk -F' *= *' '/^hostname/{print $2; exit}' "$CFG")' on UDP ${TES3MP_PORT:-25565}"
    cd "$APP"
    # Run the binary directly (not the bash wrapper) so it receives SIGTERM and shuts down cleanly.
    start_backup_loop
    export LD_LIBRARY_PATH="$APP/lib"
    as_user "$APP/tes3mp-server.x86_64"
    ;;
  backup) exec tes3mpctl backup ;;
  shell)  exec bash ;;
  *)      exec "$@" ;;
esac
