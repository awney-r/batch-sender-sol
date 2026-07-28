#!/usr/bin/env bash
# Compile BatchSender with solc and drop the ABI plus bytecode into build/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/src/BatchSender.sol"
OUT="$ROOT/build"

if ! command -v solc >/dev/null 2>&1; then
  echo "solc is not on PATH; install solc 0.8.20 or newer first" >&2
  exit 1
fi

SOLC_VERSION="$(solc --version | awk '/^Version:/ {print $2}')"
echo "using solc ${SOLC_VERSION}"

mkdir -p "$OUT"
solc --bin --abi --optimize --overwrite -o "$OUT" "$SRC"

echo "artifacts written to ${OUT}"
ls -1 "$OUT"
