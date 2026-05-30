#!/usr/bin/env bash
# Start or restart a Codex app-server daemon on a remote Linux/macOS host.

set -euo pipefail

ACTION="${1:-start}"
CODEX_HOME_DIR="${CODEX_HOME:-$HOME/.codex}"

log() { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }
warn() { printf '[%s] WARN: %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }

usage() {
  cat <<EOF
Usage:
  $(basename "$0") [start|restart|status|stop]
EOF
}

find_codex() {
  if [ -n "${CODEX_BIN:-}" ] && [ -x "$CODEX_BIN" ]; then
    printf '%s\n' "$CODEX_BIN"
    return 0
  fi
  if [ -x "$CODEX_HOME_DIR/packages/standalone/current/codex" ]; then
    printf '%s\n' "$CODEX_HOME_DIR/packages/standalone/current/codex"
    return 0
  fi
  command -v codex
}

load_runtime_env() {
  if [ -r "$CODEX_HOME_DIR/provider.env" ]; then
    set -a
    # shellcheck disable=SC1090
    . "$CODEX_HOME_DIR/provider.env"
    set +a
  fi

  if [ -r "$HOME/proxy_config.sh" ]; then
    # Optional user-managed proxy setup.
    # shellcheck disable=SC1090
    . "$HOME/proxy_config.sh" on >/dev/null 2>&1 || true
  fi
}

show_status() {
  local codex_bin="$1"
  "$codex_bin" app-server daemon version

  if command -v sqlite3 >/dev/null 2>&1 && [ -r "$CODEX_HOME_DIR/state_5.sqlite" ]; then
    sqlite3 "$CODEX_HOME_DIR/state_5.sqlite" \
      "select environment_id || char(9) || server_name || char(9) || datetime(updated_at, 'unixepoch', 'localtime') from remote_control_enrollments order by updated_at desc limit 3;" \
      2>/dev/null || true
  fi

  if command -v ss >/dev/null 2>&1; then
    ss -tnp 2>/dev/null | grep codex | grep -E ':443|127\.0\.0\.1:[0-9]+|\[::1\]:[0-9]+' || true
  fi
}

main() {
  case "$ACTION" in
    start|restart|status|stop) ;;
    -h|--help|help) usage; exit 0 ;;
    *) warn "Unknown action: $ACTION"; usage >&2; exit 2 ;;
  esac

  load_runtime_env

  local codex_bin
  codex_bin="$(find_codex)"
  log "Using codex: $codex_bin"

  case "$ACTION" in
    start)
      log "Starting Codex daemon"
      "$codex_bin" app-server daemon start
      show_status "$codex_bin"
      ;;
    restart)
      log "Restarting Codex daemon"
      "$codex_bin" app-server daemon restart || "$codex_bin" app-server daemon start
      show_status "$codex_bin"
      ;;
    status)
      show_status "$codex_bin"
      ;;
    stop)
      log "Stopping Codex daemon"
      "$codex_bin" app-server daemon stop
      ;;
  esac
}

main

