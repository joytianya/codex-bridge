#!/usr/bin/env bash
# Install launchd templates for watchdog and optional update recovery.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_UPDATE=0

usage() {
  cat <<'EOF'
Usage:
  install-launchagents.sh [--with-update]

Options:
  --with-update   Also install daily Codex Desktop patch/update recovery.
  -h, --help      Show this help.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --with-update) INSTALL_UPDATE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

install_agent() {
  local template="$1"
  local label="$2"
  local target="$HOME/Library/LaunchAgents/$label.plist"
  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
  sed \
    -e "s#__PROJECT_DIR__#$ROOT_DIR#g" \
    -e "s#__HOME__#$HOME#g" \
    "$template" > "$target"
  plutil -lint "$target" >/dev/null
  launchctl bootout "gui/$(id -u)" "$target" >/dev/null 2>&1 || true
  launchctl bootstrap "gui/$(id -u)" "$target"
  launchctl kickstart -k "gui/$(id -u)/$label" >/dev/null 2>&1 || true
  echo "Installed $target"
}

install_agent "$ROOT_DIR/examples/launchagents/com.codex-bridge.daemon-watchdog.plist" "com.codex-bridge.daemon-watchdog"

if [ "$INSTALL_UPDATE" -eq 1 ]; then
  install_agent "$ROOT_DIR/examples/launchagents/com.codex-bridge.update.plist" "com.codex-bridge.update"
fi

