#!/usr/bin/env bash
# Basic local diagnostics for codex-bridge.

set -u

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${CODEX_BRIDGE_CONFIG_DIR:-$HOME/.config/codex-bridge}"
HOSTS_FILE="${CODEX_BRIDGE_HOSTS_FILE:-$CONFIG_DIR/remote-hosts.txt}"
APP="${CODEX_APP_PATH:-/Applications/Codex.app}"
CODEX_BIN="${CODEX_BIN:-codex}"

section() { printf '\n== %s ==\n' "$*"; }
check_cmd() { command -v "$1" >/dev/null 2>&1 && echo "ok: $1" || echo "missing: $1"; }

section "Commands"
for cmd in node npm npx python3 curl ssh scp codesign; do
  check_cmd "$cmd"
done

section "Codex"
if command -v "$CODEX_BIN" >/dev/null 2>&1; then
  "$CODEX_BIN" --version 2>/dev/null || true
  "$CODEX_BIN" app-server daemon version 2>/dev/null || true
else
  echo "missing: $CODEX_BIN"
fi

section "Codex Desktop"
if [ -d "$APP" ]; then
  echo "app: $APP"
  defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || true
  defaults read "$APP/Contents/Info" CFBundleVersion 2>/dev/null || true
else
  echo "missing app: $APP"
fi

section "Auth"
if [ -r "$HOME/.codex/auth.json" ]; then
  echo "ok: ~/.codex/auth.json exists"
else
  echo "missing: ~/.codex/auth.json"
fi

section "Remote hosts"
if [ -r "$HOSTS_FILE" ]; then
  cat "$HOSTS_FILE"
else
  echo "missing: $HOSTS_FILE"
fi

section "Scripts"
for file in "$ROOT_DIR"/scripts/*.sh "$ROOT_DIR"/remote/*.sh; do
  [ -f "$file" ] || continue
  bash -n "$file" && echo "ok: $file" || echo "bad: $file"
done

