#!/usr/bin/env bash
# TES3MP dedicated server installer.
#
# Installs the TES3MP server on a Linux host, runs it as a systemd service under
# its own user, opens the firewall and sets up daily backups. Safe to run again:
# a second run keeps your world data and only changes the settings you pass.
#
#   curl -fsSL https://raw.githubusercontent.com/GHCANX/TES3MP-DEPLOYMENT/main/install.sh \
#     | sudo bash -s -- --name "My Morrowind server"
#
# Run with --help for every option.
set -Eeuo pipefail

REPO_RAW="${TES3MP_REPO_RAW:-https://raw.githubusercontent.com/GHCANX/TES3MP-DEPLOYMENT/main}"

# ---- defaults (each can also be set with an environment variable) -----------
NAME="${TES3MP_NAME:-}"
PASSWORD="${TES3MP_PASSWORD-__unset__}"
PORT="${TES3MP_PORT:-}"
MAX_PLAYERS="${TES3MP_MAX_PLAYERS:-}"
LOG_LEVEL="${TES3MP_LOG_LEVEL:-}"
MASTER="${TES3MP_MASTER:-}"            # true/false: list in the public server browser
INSTALL_DIR="${TES3MP_DIR:-/opt/tes3mp}"
SERVICE_USER="${TES3MP_USER:-tes3mp}"
VERSION="${TES3MP_VERSION:-}"
URL="${TES3MP_URL:-}"
SHA256="${TES3MP_SHA256:-}"
FIREWALL=1
SERVICE=1
BACKUPS=1
BACKUP_KEEP="${TES3MP_BACKUP_KEEP:-14}"
UPGRADE_SYSTEM=0
AUTO_UPDATES=0
ASSUME_YES=0

# Empty when piped from curl, so support files then come from the repo.
SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

log()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
trap 'die "install failed at line $LINENO: $BASH_COMMAND"' ERR

usage() {
  cat <<'EOF'
Usage: install.sh [options]

Server settings
  -n, --name NAME          Name shown in the TES3MP server browser
  -p, --password PASS      Server password (empty for none)
      --port PORT          UDP port to listen on (default 25565)
      --max-players N      Maximum players (default 64)
      --log-level N        0 verbose ... 4 fatal only (default 1)
      --private            Do not list the server in the public server browser
      --public             List the server in the public server browser (default)

Install
      --version VER        TES3MP version to install (default: pinned in versions.env)
      --url URL            Download URL of a server build (with --sha256)
      --sha256 HASH        Expected SHA-256 of the download
      --dir DIR            Install directory (default /opt/tes3mp)
      --user USER          System user that runs the server (default tes3mp)
      --no-firewall        Do not touch the firewall
      --no-service         Do not install or start the systemd service
      --no-backups         Do not schedule daily backups
      --backup-keep N      Number of backups to keep (default 14)
      --upgrade-system     Also upgrade all system packages first
      --auto-updates       Turn on automatic OS security updates (apt and dnf systems)
  -y, --yes                Never prompt; use defaults for anything not given
  -h, --help               Show this help

Every setting can also come from an environment variable: TES3MP_NAME,
TES3MP_PASSWORD, TES3MP_PORT, TES3MP_MAX_PLAYERS, TES3MP_LOG_LEVEL,
TES3MP_MASTER, TES3MP_DIR, TES3MP_USER, TES3MP_VERSION, TES3MP_URL,
TES3MP_SHA256, TES3MP_BACKUP_KEEP.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--name)        NAME="${2?}"; shift 2 ;;
    -p|--password)    PASSWORD="${2-}"; shift 2 ;;
    --port)           PORT="${2?}"; shift 2 ;;
    --max-players)    MAX_PLAYERS="${2?}"; shift 2 ;;
    --log-level)      LOG_LEVEL="${2?}"; shift 2 ;;
    --private)        MASTER=false; shift ;;
    --public)         MASTER=true; shift ;;
    --version)        VERSION="${2?}"; shift 2 ;;
    --url)            URL="${2?}"; shift 2 ;;
    --sha256)         SHA256="${2?}"; shift 2 ;;
    --dir)            INSTALL_DIR="${2?}"; shift 2 ;;
    --user)           SERVICE_USER="${2?}"; shift 2 ;;
    --no-firewall)    FIREWALL=0; shift ;;
    --no-service)     SERVICE=0; shift ;;
    --no-backups)     BACKUPS=0; shift ;;
    --backup-keep)    BACKUP_KEEP="${2?}"; shift 2 ;;
    --upgrade-system) UPGRADE_SYSTEM=1; shift ;;
    --auto-updates)   AUTO_UPDATES=1; shift ;;
    -y|--yes)         ASSUME_YES=1; shift ;;
    -h|--help)        usage; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done

# ---- checks -------------------------------------------------------------------
[[ $EUID -eq 0 ]] || die "run as root (for example: sudo bash install.sh)"
[[ "$(uname -m)" == "x86_64" ]] || die "TES3MP only publishes x86_64 Linux server builds; this machine is $(uname -m)"
[[ "$INSTALL_DIR" == /* ]] || die "--dir must be an absolute path"
[[ -z "$PORT" || "$PORT" =~ ^[0-9]+$ ]] || die "--port must be a number"
[[ -z "$MAX_PLAYERS" || "$MAX_PLAYERS" =~ ^[0-9]+$ ]] || die "--max-players must be a number"
[[ -z "$LOG_LEVEL" || "$LOG_LEVEL" =~ ^[0-4]$ ]] || die "--log-level must be 0 to 4"
[[ "$BACKUP_KEEP" =~ ^[0-9]+$ ]] || die "--backup-keep must be a number"

HAVE_SYSTEMD=0
[[ -d /run/systemd/system ]] && HAVE_SYSTEMD=1

if   command -v apt-get >/dev/null; then PKG=apt
elif command -v dnf     >/dev/null; then PKG=dnf
elif command -v pacman  >/dev/null; then PKG=pacman
else die "unsupported system: need apt (Debian/Ubuntu), dnf (Fedora/RHEL/Rocky/Alma) or pacman (Arch)"
fi

# Fetch a support file: from this checkout if present, otherwise from the repo.
fetch_support() { # fetch_support <repo path> <destination>
  if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/$1" ]]; then
    install -m "${3:-0644}" "$SCRIPT_DIR/$1" "$2"
  else
    curl -fsSL --retry 3 "$REPO_RAW/$1" -o "$2.tmp" && install -m "${3:-0644}" "$2.tmp" "$2" && rm -f "$2.tmp"
  fi
}

# ---- packages -----------------------------------------------------------------
DID_PACKAGES=0
install_packages() {
  DID_PACKAGES=1
  log "Installing dependencies ($PKG)"
  case "$PKG" in
    apt)
      export DEBIAN_FRONTEND=noninteractive
      apt-get update -y -q
      if [[ $UPGRADE_SYSTEM -eq 1 ]]; then apt-get upgrade -y -q; fi
      apt-get install -y -q --no-install-recommends ca-certificates curl tar gzip jq luajit libluajit-5.1-2
      # Do not install the distro lua-cjson: it lacks functions CoreScripts call and stops the server.
      if [[ $FIREWALL -eq 1 ]] && ! command -v firewall-cmd >/dev/null; then
        apt-get install -y -q --no-install-recommends ufw
      fi
      ;;
    dnf)
      if [[ $UPGRADE_SYSTEM -eq 1 ]]; then dnf upgrade -y -q; fi
      # Images with curl-minimal conflict with the full curl package, so only add curl if missing.
      local pkgs=(ca-certificates tar gzip findutils gawk util-linux bzip2-libs jq luajit shadow-utils)
      command -v curl >/dev/null || pkgs+=(curl)
      if ! dnf install -y -q "${pkgs[@]}"; then
        # RHEL, Rocky and Alma ship luajit in EPEL.
        dnf install -y -q epel-release && dnf install -y -q "${pkgs[@]}"
      fi
      ;;
    pacman)
      if [[ $UPGRADE_SYSTEM -eq 1 ]]; then pacman -Syu --noconfirm; fi
      pacman -Sy --noconfirm --needed ca-certificates curl tar gzip findutils gawk util-linux jq luajit
      ;;
  esac
}

# Make sure we have curl before anything needs it.
command -v curl >/dev/null || install_packages

# ---- version ------------------------------------------------------------------
if [[ -z "$URL" ]]; then
  VERSIONS_FILE="$(mktemp)"
  fetch_support versions.env "$VERSIONS_FILE"
  # shellcheck disable=SC1090
  PINNED_VERSION="$(. "$VERSIONS_FILE"; echo "$TES3MP_VERSION")"
  if [[ -z "$VERSION" || "$VERSION" == "$PINNED_VERSION" ]]; then
    # shellcheck disable=SC1090
    . "$VERSIONS_FILE"
    VERSION="$TES3MP_VERSION"; URL="$TES3MP_URL"; SHA256="$TES3MP_SHA256"
  else
    die "version $VERSION is not pinned in versions.env; pass --url and --sha256 for it"
  fi
  rm -f "$VERSIONS_FILE"
fi
[[ -n "$VERSION" ]] || VERSION="custom-$(printf '%s' "$URL" | sha256sum | cut -c1-12)"
[[ -n "$SHA256" ]] || warn "no --sha256 given: the download will not be verified"

# ---- prompt for a name on a first interactive install ---------------------------
CFG="$INSTALL_DIR/config/tes3mp-server.cfg"
FIRST_INSTALL=0
[[ -f "$CFG" ]] || FIRST_INSTALL=1
if [[ $FIRST_INSTALL -eq 1 && -z "$NAME" && $ASSUME_YES -eq 0 && -r /dev/tty ]]; then
  read -r -p "Server name as shown in the server browser [TES3MP server]: " NAME </dev/tty || true
fi
if [[ $FIRST_INSTALL -eq 1 ]]; then
  : "${NAME:=TES3MP server}" "${PORT:=25565}" "${MAX_PLAYERS:=64}" "${LOG_LEVEL:=1}" "${MASTER:=true}"
fi

if [[ $DID_PACKAGES -eq 0 ]]; then install_packages; fi

# ---- user and directories -----------------------------------------------------------
if ! id "$SERVICE_USER" >/dev/null 2>&1; then
  log "Creating system user $SERVICE_USER"
  NOLOGIN="$(command -v nologin || echo /usr/sbin/nologin)"
  useradd --system --home-dir "$INSTALL_DIR/home" --no-create-home --shell "$NOLOGIN" "$SERVICE_USER"
fi
mkdir -p "$INSTALL_DIR"/{releases,config,backups,home,bin}

# ---- download and unpack the server ------------------------------------------------------
RELEASE_DIR="$INSTALL_DIR/releases/$VERSION"
if [[ -x "$RELEASE_DIR/tes3mp-server.x86_64" ]]; then
  log "TES3MP $VERSION is already downloaded"
else
  log "Downloading TES3MP $VERSION"
  TMP="$(mktemp -d)"
  curl -fL --retry 3 --progress-bar "$URL" -o "$TMP/server.tar.gz"
  if [[ -n "$SHA256" ]]; then
    echo "$SHA256  $TMP/server.tar.gz" | sha256sum -c --quiet - || die "checksum mismatch for $URL"
  fi
  mkdir -p "$TMP/x"
  tar -xzf "$TMP/server.tar.gz" -C "$TMP/x" 2>/dev/null || [[ -d "$TMP/x/TES3MP-server" ]] || die "could not unpack $URL"
  SRC="$(find "$TMP/x" -maxdepth 2 -name tes3mp-server.x86_64 -printf '%h\n' | head -n1)"
  [[ -n "$SRC" ]] || die "the archive does not contain tes3mp-server.x86_64"
  rm -rf "$RELEASE_DIR"
  mv "$SRC" "$RELEASE_DIR"
  rm -rf "$TMP"
fi

# The build is linked against Debian library names. Fedora/RHEL name bzip2's
# library libbz2.so.1 instead of libbz2.so.1.0, so point the bundled lib dir at it.
if [[ ! -e "$RELEASE_DIR/lib/libbz2.so.1.0" ]] && ! ldconfig -p 2>/dev/null | grep -q 'libbz2\.so\.1\.0 '; then
  for f in /usr/lib64/libbz2.so.1 /usr/lib/x86_64-linux-gnu/libbz2.so.1 /usr/lib/libbz2.so.1 /lib64/libbz2.so.1; do
    if [[ -e "$f" ]]; then ln -sfn "$f" "$RELEASE_DIR/lib/libbz2.so.1.0"; break; fi
  done
fi
MISSING="$(cd "$RELEASE_DIR" && LD_LIBRARY_PATH=./lib ldd ./tes3mp-server.x86_64 2>/dev/null | awk '/not found/{print $1}' | tr '\n' ' ' || true)"
[[ -z "$MISSING" ]] || die "the server is missing system libraries: $MISSING"

# World data and CoreScripts live outside the release so upgrades keep them.
if [[ ! -d "$INSTALL_DIR/server" ]]; then
  log "Creating server data in $INSTALL_DIR/server"
  cp -a "$RELEASE_DIR/server" "$INSTALL_DIR/server"
fi

# ---- config ----------------------------------------------------------------------------
# set_cfg <file> <section> <key> <value>: set key in [section], adding it if missing.
set_cfg() {
  K="$3" V="$4" S="$2" awk '
    BEGIN { s = ENVIRON["S"]; k = ENVIRON["K"]; v = ENVIRON["V"] }
    /^\[.*\]/ { if (insec && !done) { print k " = " v; done = 1 } insec = ($0 == "[" s "]") }
    insec && !done && $0 ~ "^[[:space:]]*" k "[[:space:]]*=" { print k " = " v; done = 1; next }
    { print }
    END { if (!done) { if (!insec) print "[" s "]"; print k " = " v } }
  ' "$1" > "$1.tmp" && cat "$1.tmp" > "$1" && rm -f "$1.tmp"
}

if [[ $FIRST_INSTALL -eq 1 ]]; then
  cp "$RELEASE_DIR/tes3mp-server-default.cfg" "$CFG"
fi
# The package ships with a relative home; point it at our persistent data.
set_cfg "$CFG" Plugins home "$INSTALL_DIR/server"
set_if() { if [[ -n "$4" ]]; then set_cfg "$CFG" "$1" "$2" "$4"; fi; } # set_if section key _ value
set_if General hostname       - "$NAME"
set_if General port           - "$PORT"
set_if General maximumPlayers - "$MAX_PLAYERS"
set_if General logLevel       - "$LOG_LEVEL"
set_if MasterServer enabled   - "$MASTER"
if [[ "$PASSWORD" != "__unset__" ]]; then set_cfg "$CFG" General password "$PASSWORD"; fi
chmod 0640 "$CFG"

# The server reads tes3mp-server-default.cfg from its own folder.
ln -sfn "$CFG" "$RELEASE_DIR/tes3mp-server-default.cfg"
ln -sfn "$RELEASE_DIR" "$INSTALL_DIR/current.new" && mv -Tf "$INSTALL_DIR/current.new" "$INSTALL_DIR/current"

# ---- helper, settings file ----------------------------------------------------------------
fetch_support scripts/tes3mpctl "$INSTALL_DIR/bin/tes3mpctl" 0755
ln -sfn "$INSTALL_DIR/bin/tes3mpctl" /usr/local/bin/tes3mpctl
fetch_support install.sh "$INSTALL_DIR/bin/install.sh" 0755 2>/dev/null || true
cat > /etc/default/tes3mp <<EOF
# Written by install.sh; read by tes3mpctl and the systemd units.
TES3MP_DIR=$INSTALL_DIR
TES3MP_USER=$SERVICE_USER
TES3MP_VERSION=$VERSION
TES3MP_BACKUP_KEEP=$BACKUP_KEEP
EOF

chown -R "$SERVICE_USER:$SERVICE_USER" "$INSTALL_DIR/server" "$INSTALL_DIR/config" "$INSTALL_DIR/backups" "$INSTALL_DIR/home"
chown root:root "$INSTALL_DIR" "$INSTALL_DIR/releases"

# ---- firewall ----------------------------------------------------------------------------------
GAME_PORT="$(awk -F' *= *' '/^port/{print $2; exit}' "$CFG")"
if [[ $FIREWALL -eq 1 ]]; then
  if command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
    log "Opening UDP $GAME_PORT in firewalld"
    firewall-cmd --permanent --add-port="$GAME_PORT/udp" >/dev/null
    firewall-cmd --reload >/dev/null
  elif command -v ufw >/dev/null; then
    SSH_PORT="$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}' || true)"
    log "Opening UDP $GAME_PORT and SSH ${SSH_PORT:-22}/tcp in ufw"
    ufw allow "${SSH_PORT:-22}/tcp" >/dev/null
    ufw allow "$GAME_PORT/udp" >/dev/null
    ufw --force enable >/dev/null || warn "could not enable ufw (normal inside a container)"
  else
    warn "no firewall tool found; make sure UDP $GAME_PORT is open"
  fi
fi

# ---- automatic OS security updates ---------------------------------------------------------
if [[ $AUTO_UPDATES -eq 1 ]]; then
  case "$PKG" in
    apt)
      log "Turning on automatic security updates (unattended-upgrades)"
      apt-get install -y -q --no-install-recommends unattended-upgrades
      printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' > /etc/apt/apt.conf.d/20auto-upgrades
      ;;
    dnf)
      log "Turning on automatic security updates (dnf-automatic)"
      if dnf install -y -q dnf-automatic >/dev/null 2>&1 && [[ -f /etc/dnf/automatic.conf ]]; then
        sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf
        if [[ $HAVE_SYSTEMD -eq 1 ]]; then systemctl enable --now dnf-automatic.timer >/dev/null 2>&1 || true; fi
      elif dnf install -y -q dnf5-plugin-automatic >/dev/null 2>&1; then
        mkdir -p /etc/dnf
        printf '[commands]\nupgrade_type = security\napply_updates = yes\n' > /etc/dnf/automatic.conf
        if [[ $HAVE_SYSTEMD -eq 1 ]]; then systemctl enable --now dnf5-automatic.timer >/dev/null 2>&1 || true; fi
      else
        warn "could not set up automatic updates with dnf"
      fi
      ;;
    pacman) warn "--auto-updates is not supported on Arch; update with pacman -Syu yourself" ;;
  esac
fi

# ---- service --------------------------------------------------------------------------------------
if [[ $SERVICE -eq 1 && $HAVE_SYSTEMD -eq 1 ]]; then
  log "Installing systemd service"
  cat > /etc/systemd/system/tes3mp.service <<EOF
[Unit]
Description=TES3MP dedicated server
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=$SERVICE_USER
Group=$SERVICE_USER
Environment=HOME=$INSTALL_DIR/home
Environment=LD_LIBRARY_PATH=$INSTALL_DIR/current/lib
WorkingDirectory=$INSTALL_DIR/current
ExecStart=$INSTALL_DIR/current/tes3mp-server.x86_64
Restart=on-failure
RestartSec=5
TimeoutStopSec=30
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$INSTALL_DIR/server $INSTALL_DIR/config $INSTALL_DIR/home $INSTALL_DIR/backups

[Install]
WantedBy=multi-user.target
EOF
  cat > /etc/systemd/system/tes3mp-backup.service <<EOF
[Unit]
Description=Back up TES3MP world data

[Service]
Type=oneshot
ExecStart=$INSTALL_DIR/bin/tes3mpctl backup
EOF
  cat > /etc/systemd/system/tes3mp-backup.timer <<EOF
[Unit]
Description=Daily TES3MP backup

[Timer]
OnCalendar=daily
RandomizedDelaySec=30m
Persistent=true

[Install]
WantedBy=timers.target
EOF
  systemctl daemon-reload
  systemctl enable tes3mp.service >/dev/null 2>&1
  if [[ $BACKUPS -eq 1 ]]; then
    systemctl enable --now tes3mp-backup.timer >/dev/null 2>&1
  else
    systemctl disable --now tes3mp-backup.timer >/dev/null 2>&1 || true
  fi
  systemctl restart tes3mp.service
  sleep 3
  systemctl is-active --quiet tes3mp.service || die "the server did not start; see: journalctl -u tes3mp -n 50"
  STARTED="running as the systemd service 'tes3mp'"
elif [[ $SERVICE -eq 1 ]]; then
  warn "systemd is not running here, so no service was installed"
  STARTED="installed (start it with: tes3mpctl run)"
else
  STARTED="installed (service not set up, --no-service)"
fi

IP="$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}' || true)"
NAME_NOW="$(awk -F' *= *' '/^hostname/{print $2; exit}' "$CFG")"
cat <<EOF

TES3MP $VERSION is $STARTED.
  Server name : $NAME_NOW
  Address     : ${IP:-<server IP>}:$GAME_PORT (UDP)
  Config      : $CFG
  World data  : $INSTALL_DIR/server/data
  Manage it   : tes3mpctl help  (status, logs, admin, script add, backup, ...)

If your host has its own cloud firewall (security group), also allow UDP $GAME_PORT there.
EOF
