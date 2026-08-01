#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOLC_BIN="${SOLC_BIN:-solc}"

"$SOLC_BIN" --version
mkdir -p "$ROOT/build"
"$SOLC_BIN" --bin --abi "$ROOT/FlashGuard.sol" -o "$ROOT/build" --overwrite
