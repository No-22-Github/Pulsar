#!/usr/bin/env bash
set -euo pipefail
host="${1:?Usage: scripts/studio.sh user@phone [--stop]}"
dir="${XDG_CACHE_HOME:-$HOME/.cache}/pulsar"
mkdir -p -m 700 "$dir"
socket="$dir/studio-%C"
if [[ ${2:-} == --stop ]]; then
  exec ssh -S "$socket" -O exit "$host"
fi
if ! ssh -S "$socket" -O check "$host" 2>/dev/null; then
  ssh -M -S "$socket" -fNT -o ExitOnForwardFailure=yes -o ServerAliveInterval=20 \
    -L 127.0.0.1:8787:127.0.0.1:8787 "$host"
fi
url=$(ssh -S "$socket" "$host" 'if [ "$(systemctl show -p User --value pulsar.service)" = root ]; then cat /var/lib/pulsar-root/board.toml.studio; else cat /var/lib/pulsar/board.toml.studio; fi')
[[ "$url" =~ ^http://127\.0\.0\.1:8787/#[0-9a-f]{32}$ ]] || { echo 'Check Studio port and service.' >&2; exit 1; }
if [[ $(uname) == Darwin ]]; then
  open "$url"
else
  xdg-open "$url"
fi
