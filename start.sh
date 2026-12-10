#!/usr/bin/env bash
# Kept so the old instructions (wget start.sh && ./start.sh) still work.
# The installer is now install.sh; run it with --help to see every option.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$HERE/install.sh" ]]; then
  exec bash "$HERE/install.sh" "$@"
fi
curl -fsSL https://raw.githubusercontent.com/GHCANX/TES3MP-DEPLOYMENT/main/install.sh -o /tmp/tes3mp-install.sh
exec bash /tmp/tes3mp-install.sh "$@"
