#!/bin/bash
# Cloud sessions: install the APK reverse-engineering tools REA uses (tools/re/install.sh).
# Each tool is pinned and skipped when already installed, so later starts are instant.
set -euo pipefail
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi
cd "${CLAUDE_PROJECT_DIR:-.}"
bash tools/re/install.sh --ghidra
if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
  echo "source \"$PWD/.tools/re/env.sh\"" >> "$CLAUDE_ENV_FILE"
fi
