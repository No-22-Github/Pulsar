#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -d build-deps/6.8.3/macos ]]; then
  export CMAKE_PREFIX_PATH="$PWD/build-deps/6.8.3/macos${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"
fi
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build --parallel 5
if [[ $(uname) == Darwin ]]; then
  exec build/Pulsar.app/Contents/MacOS/Pulsar "$@"
fi
exec build/pulsar "$@"
