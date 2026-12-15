#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
set -euo pipefail
cd "$(dirname "$0")/.."
moon build examples/map-demo/bridge --target js --release
mkdir -p _build/map-demo
cp _build/js/release/build/examples/map-demo/bridge/bridge.js _build/map-demo/bridge.mjs

(cd tools/s2-oracle-go && GOOS=js GOARCH=wasm go build -o ../../_build/map-demo/go-s2.wasm ./cmd/map-wasm)
wasm_exec="$(go env GOROOT)/lib/wasm/wasm_exec.js"
if [[ ! -f "$wasm_exec" ]]; then wasm_exec="$(go env GOROOT)/misc/wasm/wasm_exec.js"; fi
cp "$wasm_exec" _build/map-demo/wasm_exec.js
