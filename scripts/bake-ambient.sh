#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
"${QSB:-qsb}" --qt6 -o shaders/ambient.frag.qsb shaders/ambient.frag
