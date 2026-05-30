#!/usr/bin/env bash
# Update Codex Desktop if requested, then patch local plugin/WHAM auth support.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${CODEX_APP_PATH:-/Applications/Codex.app}"
APPCAST_URL="${CODEX_APPCAST_URL:-https://persistent.oaistatic.com/codex-app-prod/appcast.xml}"
PATCHER="$ROOT_DIR/scripts/patch-codex-desktop.mjs"
SIGN_IDENTITY="${CODEX_BRIDGE_SIGN_IDENTITY:--}"

DO_UPDATE=1
DO_PATCH=1
DO_LAUNCH=1
FORCE_UPDATE=0
KILL_STALE_KERNELS=0

log() { printf '[codex-bridge] %s\n' "$*"; }
warn() { printf '[codex-bridge][warn] %s\n' "$*" >&2; }
die() { printf '[codex-bridge][error] %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage:
  fix-after-update.sh [options]

Options:
  --skip-update                 Do not download/install Codex.app updates.
  --force-update                Reinstall the latest appcast build.
  --skip-patch                  Do not patch app.asar.
  --update-only                 Only update Codex.app.
  --no-launch                   Do not launch Codex.app after patching.
  --kill-stale-plugin-kernels   Kill stale Codex plugin kernel processes.
  --sign-identity ID            codesign identity. Default: "-" (ad-hoc).
  -h, --help                    Show this help.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --skip-update) DO_UPDATE=0; shift ;;
    --force-update) FORCE_UPDATE=1; shift ;;
    --skip-patch) DO_PATCH=0; shift ;;
    --update-only) DO_UPDATE=1; DO_PATCH=0; DO_LAUNCH=0; shift ;;
    --no-launch) DO_LAUNCH=0; shift ;;
    --kill-stale-plugin-kernels) KILL_STALE_KERNELS=1; shift ;;
    --sign-identity)
      [ "$#" -ge 2 ] || die "--sign-identity requires a value"
      SIGN_IDENTITY="$2"
      shift 2
      ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1" ;;
  esac
done

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing command: $1"
}

app_version() {
  defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || true
}

app_build() {
  defaults read "$APP/Contents/Info" CFBundleVersion 2>/dev/null || true
}

latest_appcast_info() {
  python3 - "$1" <<'PY'
import sys
import xml.etree.ElementTree as ET

ns = {"sparkle": "http://www.andymatuschak.org/xml-namespaces/sparkle"}
root = ET.parse(sys.argv[1]).getroot()

for item in root.findall("./channel/item"):
    hardware = (item.findtext("sparkle:hardwareRequirements", namespaces=ns) or "").strip()
    if hardware and hardware != "arm64":
        continue
    build = (item.findtext("sparkle:version", namespaces=ns) or "").strip()
    version = (item.findtext("sparkle:shortVersionString", namespaces=ns) or item.findtext("title") or "").strip()
    enclosure = item.find("enclosure")
    url = enclosure.attrib.get("url", "").strip() if enclosure is not None else ""
    length = enclosure.attrib.get("length", "").strip() if enclosure is not None else ""
    if build and version and url:
        print("\t".join([version, build, url, length]))
        raise SystemExit(0)

raise SystemExit("No compatible Codex app update found in appcast")
PY
}

quit_codex() {
  if pgrep -x Codex >/dev/null 2>&1; then
    log "Quitting Codex.app"
    osascript -e 'quit app "Codex"' >/dev/null 2>&1 || true
    for _ in $(seq 1 40); do
      pgrep -x Codex >/dev/null 2>&1 || return 0
      sleep 0.25
    done
    pkill -TERM -x Codex 2>/dev/null || true
    sleep 1
  fi
}

install_latest_codex() {
  local work appcast info latest_version latest_build latest_url latest_length current_build current_version
  work="$(mktemp -d /tmp/codex_bridge_update_XXXXXX)"
  trap 'rm -rf "$work"' RETURN

  appcast="$work/appcast.xml"
  log "Checking appcast: $APPCAST_URL"
  curl -fsSL "$APPCAST_URL" -o "$appcast"
  info="$(latest_appcast_info "$appcast")"
  IFS=$'\t' read -r latest_version latest_build latest_url latest_length <<< "$info"

  current_version="$(app_version)"
  current_build="$(app_build)"
  log "Current Codex.app: ${current_version:-unknown} build ${current_build:-unknown}"
  log "Latest Codex.app: ${latest_version:-unknown} build ${latest_build:-unknown}"

  if [ "$FORCE_UPDATE" -eq 0 ] && [[ "$current_build" =~ ^[0-9]+$ ]] && [[ "$latest_build" =~ ^[0-9]+$ ]] && [ "$current_build" -ge "$latest_build" ]; then
    log "Codex.app is already current"
    return 0
  fi

  local zip_path unpack_dir new_app backup_root backup_app
  zip_path="$work/$(basename "$latest_url")"
  unpack_dir="$work/unpacked"
  mkdir -p "$unpack_dir"

  log "Downloading ${latest_version} ${latest_length:+($latest_length bytes)}"
  curl -fL --progress-bar -o "$zip_path" "$latest_url"
  ditto -x -k "$zip_path" "$unpack_dir"
  new_app="$(find "$unpack_dir" -maxdepth 3 -type d -name 'Codex.app' -print -quit)"
  [ -d "$new_app" ] || die "Downloaded update did not contain Codex.app"

  codesign --verify --deep --strict "$new_app" >/dev/null 2>&1 || die "Downloaded Codex.app signature verification failed"
  quit_codex

  backup_root="$HOME/.codex/backups/codex-bridge"
  mkdir -p "$backup_root"
  backup_app="$backup_root/Codex-${current_version:-unknown}-${current_build:-unknown}-$(date +%Y%m%d%H%M%S).app"
  log "Backing up current app to $backup_app"
  mv "$APP" "$backup_app"

  log "Installing Codex.app"
  if ! ditto "$new_app" "$APP"; then
    warn "Install failed; restoring backup"
    rm -rf "$APP"
    mv "$backup_app" "$APP"
    die "Codex.app install failed"
  fi
}

patch_app() {
  local asar work
  asar="$APP/Contents/Resources/app.asar"
  [ -f "$asar" ] || die "app.asar not found: $asar"

  work="$(mktemp -d /tmp/codex_bridge_patch_XXXXXX)"
  trap 'rm -rf "$work"' RETURN

  quit_codex
  log "Extracting app.asar"
  npx --yes @electron/asar extract "$asar" "$work"

  log "Applying codex-bridge patches"
  node "$PATCHER" "$work"

  log "Repacking app.asar"
  cp "$asar" "$asar.bak.codex-bridge"
  npx --yes @electron/asar pack "$work" "$asar"

  log "Signing Codex.app with identity: $SIGN_IDENTITY"
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP" >/dev/null
}

kill_stale_kernels() {
  local pids
  pids="$(ps -axo pid,command | awk '/Codex\\.app\\/Contents\\/Resources\\/node .*kernel\\.js/ { print $1 }')"
  [ -n "$pids" ] || return 0
  log "Killing stale plugin kernel processes: $pids"
  while IFS= read -r pid; do
    [ -n "$pid" ] && kill -TERM "$pid" 2>/dev/null || true
  done <<< "$pids"
}

main() {
  [ -d "$APP" ] || die "Codex.app not found at $APP"
  require_cmd curl
  require_cmd node
  require_cmd npx
  require_cmd python3
  require_cmd ditto
  require_cmd codesign

  if [ "$DO_UPDATE" -eq 1 ]; then
    install_latest_codex
  else
    log "Skipping update"
  fi

  if [ "$DO_PATCH" -eq 1 ]; then
    patch_app
  else
    log "Skipping patch"
  fi

  if [ "$KILL_STALE_KERNELS" -eq 1 ]; then
    kill_stale_kernels
  fi

  if [ "$DO_LAUNCH" -eq 1 ]; then
    log "Launching Codex.app"
    open "$APP"
  fi

  log "Done"
}

main

