#!/usr/bin/env bash
# Run the same headless checks used by the GitHub Actions pipeline.
# Usage: GODOT_BIN=/path/to/godot ./godot/run_qa.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
TIMEOUT_BIN="${TIMEOUT_BIN:-timeout}"

if ! command -v "${GODOT_BIN}" >/dev/null 2>&1 && [[ ! -x "${GODOT_BIN}" ]]; then
  echo "Godot was not found. Install Godot 4.7.2 or set GODOT_BIN=/path/to/godot." >&2
  exit 127
fi

run_with_timeout() {
  local seconds="$1"
  shift
  if command -v "${TIMEOUT_BIN}" >/dev/null 2>&1; then
    "${TIMEOUT_BIN}" "${seconds}s" "$@"
  else
    "$@"
  fi
}

run_test() {
  local label="$1"
  local seconds="$2"
  local scene="$3"
  echo
  echo "===== ${label} ====="
  run_with_timeout "${seconds}" "${GODOT_BIN}" --headless --path "${SCRIPT_DIR}" "${scene}"
}

export GODOT_SILENCE_ROOT_WARNING=1

echo "===== Import project resources ====="
"${GODOT_BIN}" --headless --editor --path "${SCRIPT_DIR}" --import --quit

echo
echo "===== Script parse smoke test ====="
run_with_timeout 120 "${GODOT_BIN}" --headless --path "${SCRIPT_DIR}" --script res://tests/script_parse_smoke.gd

run_test "Combat simulation regression" 600 res://tests/sim_test.tscn
run_test "Campaign progression and seeded runs" 300 res://tests/campaign_test.tscn
run_test "Live campaign integration and strategic war" 240 res://tests/campaign_live_test.tscn
run_test "Complete prologue flow" 120 res://tests/prologue_flow_test.tscn
run_test "Bestiary UI and roster smoke test" 120 res://tests/bestiary_ui_smoke.tscn

echo
echo "ALL CONCORD FLEET QA CHECKS PASSED"
