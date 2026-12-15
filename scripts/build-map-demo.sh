#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
set -euo pipefail
cd "$(dirname "$0")/.."
moon build examples/map-demo/bridge --target js --release
mkdir -p _build/map-demo
cp _build/js/release/build/examples/map-demo/bridge/bridge.js _build/map-demo/bridge.mjs
