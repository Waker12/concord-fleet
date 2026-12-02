#!/usr/bin/env bash
# Backwards-compatible entrypoint for the complete local QA suite.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/dev.sh" qa
