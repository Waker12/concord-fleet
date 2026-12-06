#!/usr/bin/env bash
# Concord Fleet local developer entrypoint. Keep Godot pinned to 4.7.2.
# Usage: ./godot/dev.sh {check|test <suite>|qa|build [web]|help}
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
TIMEOUT_BIN="${TIMEOUT_BIN:-timeout}"
LOG_DIR="${QA_LOG_DIR:-${TMPDIR:-/tmp}/concord-fleet-qa-logs}"
mkdir -p "$LOG_DIR"
export GODOT_SILENCE_ROOT_WARNING=1

usage() {
  cat <<'USAGE'
Concord Fleet developer toolkit

  ./godot/dev.sh check             Import resources and run script parse smoke test
  ./godot/dev.sh test combat       Combat simulation regression
  ./godot/dev.sh test campaign    Campaign progression and seeded runs
  ./godot/dev.sh test strategic    Live campaign integration and strategic war
  ./godot/dev.sh test movement|shipmove|formation|deployment|strategicai  Fleet/AI/warp suites
  ./godot/dev.sh test prologue     Complete prologue flow
  ./godot/dev.sh test bestiary     Bestiary UI and roster smoke test
  ./godot/dev.sh test refit        Refit UI and equipment smoke test
  ./godot/dev.sh test audio        Audio voice budget and priority regression
  ./godot/dev.sh test all          Run all QA suites
  ./godot/dev.sh bench              Run controlled headless simulation performance benchmarks
  ./godot/dev.sh bench-render       Run visible renderer stress test on target device/browser
  ./godot/dev.sh qa                Run checks followed by all QA suites
  ./godot/dev.sh build [web]       Export the Web preset

Environment:
  GODOT_BIN=/path/to/godot        Select Godot executable
  TIMEOUT_BIN=/path/to/timeout    Select timeout executable
  QA_LOG_DIR=/path/to/logs        Override diagnostic log directory
  QA_VERBOSE=1                    Stream full test output (default: quiet, PASS/FAIL only)
USAGE
}

die() { echo "ERROR: $*" >&2; exit 2; }

if ! command -v "$GODOT_BIN" >/dev/null 2>&1 && [[ ! -x "$GODOT_BIN" ]]; then
  die "Godot was not found. Install Godot 4.7.2 or set GODOT_BIN=/path/to/godot."
fi
if ! command -v "$TIMEOUT_BIN" >/dev/null 2>&1; then
  die "The '$TIMEOUT_BIN' command is required for bounded test execution."
fi

run_logged() {
  local label="$1" seconds="$2" log
  log="$LOG_DIR/$(date -u +%Y%m%dT%H%M%SZ)-${label//[^a-zA-Z0-9_-]/_}.log"
  shift 2
  local status=0
  if [[ "${QA_VERBOSE:-0}" == "1" ]]; then
    echo
    echo "===== $label (timeout: ${seconds}s) ====="
    echo "Log: $log"
    "$TIMEOUT_BIN" "${seconds}s" "$@" 2>&1 | tee "$log" || status=$?
  else
    # Quiet by default: full output goes to the log; only PASS/FAIL plus diagnostics reach the console.
    "$TIMEOUT_BIN" "${seconds}s" "$@" >"$log" 2>&1 || status=$?
    (( status == 0 )) || echo "Log: $log"
  fi
  if (( status == 0 )); then
    echo "PASS: $label"
    return 0
  fi
  echo "FAIL: $label (exit $status)"
  echo "--- Relevant diagnostics ---"
  if command -v python3 >/dev/null 2>&1 && [[ -f "$ROOT/tools/summarize_qa.py" ]]; then
    python3 "$ROOT/tools/summarize_qa.py" "$log" || true
  else
    grep -Ein -m 30 'SCRIPT ERROR|Parse Error|ERROR:|Assertion|assertion|FAILED|FAIL:|Timed out|timeout' "$log" || true
  fi
  echo "--- Log tail ---"
  tail -n 35 "$log" || true
  return "$status"
}

check() {
  run_logged "Shell script syntax" 30 bash -n "$ROOT/dev.sh" "$ROOT/run_qa.sh"
  run_logged "Import project resources" 180 "$GODOT_BIN" --headless --editor --path "$ROOT" --import --quit
  run_logged "GDScript parse smoke test" 120 "$GODOT_BIN" --headless --path "$ROOT" --script res://tests/script_parse_smoke.gd
}

run_suite() {
  local suite="$1" scene label seconds
  case "$suite" in
    combat) scene="sim_test.tscn"; label="Combat simulation regression"; seconds=600 ;;
    campaign) scene="campaign_test.tscn"; label="Campaign progression and seeded runs"; seconds=300 ;;
    strategic) scene="campaign_live_test.tscn"; label="Live campaign integration and strategic war"; seconds=240 ;;
    movement) scene="movement_trace_test.tscn"; label="Frame-by-frame ship movement regression"; seconds=120 ;;
    shipmove) scene="fleet_movement_test.tscn"; label="Ship controller: class handling, separation, siege"; seconds=120 ;;
    formation) scene="fleet_formation_test.tscn"; label="Battle fleet formations, anchors and wings"; seconds=120 ;;
    deployment) scene="deployment_test.tscn"; label="Deployment: reservations, arrivals, warp-out ledger"; seconds=120 ;;
    strategicai) scene="strategic_ai_test.tscn"; label="Strategic fleet controller"; seconds=120 ;;
    prologue) scene="prologue_flow_test.tscn"; label="Complete prologue flow"; seconds=120 ;;
    bestiary) scene="bestiary_ui_smoke.tscn"; label="Bestiary UI and roster smoke test"; seconds=120 ;;
    refit) scene="refit_ui_smoke.tscn"; label="Refit UI and equipment smoke test"; seconds=120 ;;
    audio) scene="audio_voice_test.tscn"; label="Audio voice management regression"; seconds=120 ;;
    *) die "Unknown test suite '$suite'. Choose combat, movement, shipmove, formation, deployment, strategicai, campaign, strategic, prologue, bestiary, refit, audio or all." ;;
  esac
  run_logged "$label" "$seconds" "$GODOT_BIN" --headless --path "$ROOT" "res://tests/$scene"
}

test_suites() {
  local suite
  for suite in "$@"; do run_suite "$suite"; done
}

build_web() {
  mkdir -p "$ROOT/build/web"
  (cd "$ROOT" && run_logged "Web export" 600 "$GODOT_BIN" --headless --path "$ROOT" --export-release "Web" build/web/index.html)
  [[ -s "$ROOT/build/web/index.html" ]] || die "Web export did not produce build/web/index.html"
  echo "Web build ready: $ROOT/build/web/index.html"
}

command="${1:-help}"
case "$command" in
  check) check ;;
  test)
    suite="${2:-}"
    [[ -n "$suite" ]] || die "Specify a test suite. Run ./godot/dev.sh help."
    if [[ "$suite" == "all" ]]; then
      check
      test_suites combat movement shipmove formation deployment strategicai campaign strategic prologue bestiary refit audio
    else
      run_suite "$suite"
    fi
    ;;
  bench)
    report="$LOG_DIR/$(date -u +%Y%m%dT%H%M%SZ)-performance.json"
    PERF_REPORT_PATH="$report" run_logged "Simulation performance benchmark" 600 "$GODOT_BIN" --headless --path "$ROOT" res://tests/perf.tscn
    echo "Performance report: $report"
    ;;
  bench-render)
    report="$LOG_DIR/$(date -u +%Y%m%dT%H%M%SZ)-render-performance.json"
    PERF_RENDER_REPORT_PATH="$report" run_logged "Visible renderer performance benchmark" 90 "$GODOT_BIN" --path "$ROOT" --resolution 1280x720 res://tests/render_perf.tscn
    echo "Rendered performance report: $report"
    ;;
  qa)
    check
    test_suites combat movement shipmove formation deployment strategicai campaign strategic prologue bestiary refit audio
    echo
    echo "ALL CONCORD FLEET QA CHECKS PASSED"
    ;;
  build)
    target="${2:-web}"
    [[ "$target" == "web" ]] || die "Only the web preset is currently configured in this toolkit."
    build_web
    ;;
  help|-h|--help) usage ;;
  *) usage; die "Unknown command '$command'." ;;
esac
