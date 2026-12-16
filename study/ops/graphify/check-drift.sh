#!/usr/bin/env bash
# Zerupt architecture drift check.
# Scans apps/api/src import specifiers directly (seconds, no graphify) and verifies the
# "dependencies point DOWN toward accounting/inventory" invariant. The graphify graph is
# for code search only; refresh it separately (README) when you want to query it.
# Exit 1 on any upward violation (import cycles are advisory, not gating).
set -uo pipefail
ROOT="/Users/hus3ain/Development/Zerupt"
GDIR="$ROOT/study/ops/graphify"

python3 "$GDIR/_arch_check.py" "--scan=$ROOT/erp"
