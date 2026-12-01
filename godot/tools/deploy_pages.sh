#!/usr/bin/env bash
# Publish the current Web export (godot/build/web) to GitHub Pages (gh-pages branch).
# Usage (from the repo root, after exporting the "Web" preset):  bash godot/tools/deploy_pages.sh
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
WEB="$ROOT/godot/build/web"
TMP="$(mktemp -d)"
git -C "$ROOT" fetch origin gh-pages
git -C "$ROOT" worktree add "$TMP" gh-pages
cp "$WEB"/index.{html,js,wasm,pck,png,icon.png,apple-touch-icon.png,audio.worklet.js,audio.position.worklet.js} "$TMP/"
touch "$TMP/.nojekyll"
git -C "$TMP" add -A
git -C "$TMP" commit -m "Update web build" || echo "No changes to publish"
git -C "$TMP" push origin gh-pages
git -C "$ROOT" worktree remove --force "$TMP"
echo "Live in a minute at https://waker12.github.io/concord-fleet/"
