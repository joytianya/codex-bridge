#!/usr/bin/env bash
# Watch local and remote Codex daemons; restart unhealthy ones.

set -u

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CODEX_BIN="${CODEX_BIN:-codex}"
RESTART_SCRIPT="${RESTART_SCRIPT:-$ROOT_DIR/scripts/restart-daemons.sh}"
CONFIG_DIR="${CODEX_BRIDGE_CONFIG_DIR:-$HOME/.config/codex-bridge}"
HOSTS_FILE="${CODEX_BRIDGE_HOSTS_FILE:-$CONFIG_DIR/remote-hosts.txt}"
SSH_CONNECT_TIMEOUT="${SSH_CONNECT_TIMEOUT:-12}"
LOCK_DIR="${TMPDIR:-/tmp}/codex-bridge-watchdog.lock"

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
warn() { printf '[%s] WARN: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >&2; }

read_hosts() {
  [ -r "$HOSTS_FILE" ] || return 0
  awk 'NF && $1 !~ /^#/ { print $1 }' "$HOSTS_FILE" | xargs 2>/dev/null || true
}

acquire_lock() {
  if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    log "Another watchdog run is active; skipping"
    exit 0
  fi
  trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT INT TERM
}

local_healthy() {
  command -v "$CODEX_BIN" >/dev/null 2>&1 || return 1
  local out
  out="$("$CODEX_BIN" app-server daemon version 2>&1)" || {
    warn "Local daemon status failed: $out"
    return 1
  }
  printf '%s\n' "$out" | grep -q '"status":"running"'
}

remote_status() {
  ssh -o BatchMode=yes -o ClearAllForwardings=yes -o ConnectTimeout="$SSH_CONNECT_TIMEOUT" \
    "$1" '$HOME/start-codex-daemon.sh status'
}

remote_healthy() {
  local output="$1"
  printf '%s\n' "$output" | grep -q '"status":"running"' || return 1
  printf '%s\n' "$output" | grep -Eq 'users:\(\("codex"|:443|127\.0\.0\.1:[0-9]+|\[::1\]:[0-9]+'
}

check_remote() {
  local host="$1"
  local out
  out="$(remote_status "$host" 2>&1)" || {
    warn "$host status check failed: $out"
    return 1
  }

  if remote_healthy "$out"; then
    log "$host healthy"
    return 0
  fi

  warn "$host unhealthy; restarting"
  ssh -o BatchMode=yes -o ClearAllForwardings=yes -o ConnectTimeout="$SSH_CONNECT_TIMEOUT" \
    "$host" '$HOME/start-codex-daemon.sh restart'
}

main() {
  acquire_lock

  if local_healthy; then
    log "Local Codex daemon healthy"
  else
    warn "Local Codex daemon unhealthy; restarting"
    "$RESTART_SCRIPT" --local-only --no-verify || warn "Local repair failed"
  fi

  local hosts host
  hosts="$(read_hosts)"
  if [ -z "$hosts" ]; then
    log "No remote hosts configured"
    return 0
  fi

  for host in $hosts; do
    check_remote "$host" || warn "$host check/repair failed"
  done
}

main

