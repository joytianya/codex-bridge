#!/usr/bin/env bash
# Restart local and remote Codex remote-control daemons.

set -u

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CODEX_BIN="${CODEX_BIN:-codex}"
CONFIG_DIR="${CODEX_BRIDGE_CONFIG_DIR:-$HOME/.config/codex-bridge}"
HOSTS_FILE="${CODEX_BRIDGE_HOSTS_FILE:-$CONFIG_DIR/remote-hosts.txt}"
LOCAL=1
REMOTE=1
VERIFY=1
RELAUNCH_DESKTOP=0
SSH_CONNECT_TIMEOUT="${SSH_CONNECT_TIMEOUT:-12}"
HOSTS="${CODEX_BRIDGE_HOSTS:-}"

log() { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }
warn() { printf '[%s] WARN: %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }

usage() {
  cat <<EOF
Usage:
  restart-daemons.sh [options]

Options:
  --local-only          Restart only this machine's managed Codex daemon.
  --remote-only         Restart only remote SSH host daemons.
  --hosts "h1 h2"       Remote SSH aliases to restart.
  --hosts-file PATH     Read remote SSH aliases from a file.
                         Default: $HOSTS_FILE
  --no-verify           Skip status checks.
  --relaunch-desktop    Quit and reopen Codex.app after local restart.
  -h, --help            Show this help.
EOF
}

read_hosts_file() {
  [ -r "$HOSTS_FILE" ] || return 0
  awk 'NF && $1 !~ /^#/ { print $1 }' "$HOSTS_FILE" | xargs 2>/dev/null || true
}

if [ -z "$HOSTS" ]; then
  HOSTS="$(read_hosts_file)"
fi

while [ "$#" -gt 0 ]; do
  case "$1" in
    --local-only) LOCAL=1; REMOTE=0; shift ;;
    --remote-only) LOCAL=0; REMOTE=1; shift ;;
    --hosts)
      [ "$#" -ge 2 ] || { warn "--hosts requires a value"; exit 2; }
      HOSTS="$2"; shift 2
      ;;
    --hosts-file)
      [ "$#" -ge 2 ] || { warn "--hosts-file requires a value"; exit 2; }
      HOSTS_FILE="$2"; HOSTS="$(read_hosts_file)"; shift 2
      ;;
    --no-verify) VERIFY=0; shift ;;
    --relaunch-desktop) RELAUNCH_DESKTOP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) warn "Unknown option: $1"; usage >&2; exit 2 ;;
  esac
done

STATUS=0

run_step() {
  "$@"
  local code=$?
  [ "$code" -eq 0 ] || STATUS=1
  return "$code"
}

restart_local_daemon() {
  command -v "$CODEX_BIN" >/dev/null 2>&1 || { warn "codex command not found: $CODEX_BIN"; return 1; }

  log "Restarting local Codex daemon"
  "$CODEX_BIN" app-server daemon restart || "$CODEX_BIN" app-server daemon start || return 1

  if [ "$VERIFY" -eq 1 ]; then
    "$CODEX_BIN" app-server daemon version || return 1
  fi
}

relaunch_desktop() {
  [ "$(uname -s)" = "Darwin" ] || return 0
  log "Relaunching Codex.app"
  osascript -e 'quit app "Codex"' >/dev/null 2>&1 || true
  sleep 1
  open -a Codex || return 1
}

restart_remote_daemon() {
  local host="$1"
  [ -n "$host" ] || return 0
  log "Restarting remote Codex daemon on $host"
  ssh -o BatchMode=yes -o ClearAllForwardings=yes -o ConnectTimeout="$SSH_CONNECT_TIMEOUT" \
    "$host" '$HOME/start-codex-daemon.sh restart'
}

main() {
  if [ "$LOCAL" -eq 1 ]; then
    run_step restart_local_daemon || warn "Local daemon restart failed"
  fi

  if [ "$RELAUNCH_DESKTOP" -eq 1 ]; then
    run_step relaunch_desktop || warn "Codex.app relaunch failed"
  fi

  if [ "$REMOTE" -eq 1 ]; then
    if [ -z "$HOSTS" ]; then
      warn "No remote hosts configured in $HOSTS_FILE"
    else
      local host
      for host in $HOSTS; do
        run_step restart_remote_daemon "$host" || warn "Remote restart failed: $host"
      done
    fi
  fi

  [ "$STATUS" -eq 0 ] && log "Done" || warn "Done with errors"
  exit "$STATUS"
}

main

