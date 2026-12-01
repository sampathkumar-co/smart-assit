#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
godot=${GODOT_BIN:-godot}
mkdir -p build/ort
touch build/.gdignore
"$godot" --headless --path . --export-release Web build/index.html
cp web/assist.js build/assist.js
cp node_modules/onnxruntime-web/dist/{ort.min.js,ort-wasm-simd-threaded.mjs,ort-wasm-simd-threaded.wasm} build/ort/
touch build/.nojekyll
for asset in index.html index.pck index.wasm assist.js yolov8n.onnx ort/ort.min.js ort/ort-wasm-simd-threaded.mjs ort/ort-wasm-simd-threaded.wasm; do
  test -s "build/$asset" || { echo "Missing build/$asset" >&2; exit 1; }
done
