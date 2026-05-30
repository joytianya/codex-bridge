#!/usr/bin/env bash
# Add an SSH alias to Codex Desktop/mobile remote control.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${CODEX_BRIDGE_CONFIG_DIR:-$HOME/.config/codex-bridge}"
HOSTS_FILE="${CODEX_BRIDGE_HOSTS_FILE:-$CONFIG_DIR/remote-hosts.txt}"
REMOTE_HELPER="$ROOT_DIR/remote/start-codex-daemon.sh"
SYNC_SCRIPT="$ROOT_DIR/scripts/sync-remote-projects.mjs"
SSH_CONNECT_TIMEOUT="${SSH_CONNECT_TIMEOUT:-12}"

ALIAS=""
DISPLAY_NAME=""
DRY_RUN=0
DO_COPY=1
DO_START=1
DO_APPLY=1
PROJECTS=()

log() { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }
die() { printf '[%s] ERROR: %s\n' "$(date '+%H:%M:%S')" "$*" >&2; exit 1; }

usage() {
  cat <<EOF
Usage:
  add-remote-server.sh <ssh-alias> [remote-project-path ...]

Options:
  --name NAME        Display name. Default: SSH alias.
  --hosts-file PATH  Remote host list. Default: $HOSTS_FILE
  --dry-run          Show what would happen without writing local/remote state.
  --no-copy          Do not copy remote helper.
  --no-start         Do not restart remote daemon.
  --no-apply         Do not ask Codex.app to apply config.
  -h, --help         Show this help.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --name)
      [ "$#" -ge 2 ] || die "--name requires a value"
      DISPLAY_NAME="$2"; shift 2
      ;;
    --hosts-file)
      [ "$#" -ge 2 ] || die "--hosts-file requires a value"
      HOSTS_FILE="$2"; shift 2
      ;;
    --dry-run) DRY_RUN=1; shift ;;
    --no-copy) DO_COPY=0; shift ;;
    --no-start) DO_START=0; shift ;;
    --no-apply) DO_APPLY=0; shift ;;
    -h|--help) usage; exit 0 ;;
    -*)
      die "Unknown option: $1"
      ;;
    *)
      if [ -z "$ALIAS" ]; then
        ALIAS="$1"
      else
        PROJECTS+=("$1")
      fi
      shift
      ;;
  esac
done

[ -n "$ALIAS" ] || { usage >&2; exit 2; }
[ -n "$DISPLAY_NAME" ] || DISPLAY_NAME="$ALIAS"

SSH_ARGS=(-o BatchMode=yes -o ClearAllForwardings=yes -o ConnectTimeout="$SSH_CONNECT_TIMEOUT")

remote_shell() {
  ssh "${SSH_ARGS[@]}" "$ALIAS" "$@"
}

append_host() {
  if [ "$DRY_RUN" -eq 1 ]; then
    log "dry-run: would add $ALIAS to $HOSTS_FILE"
    return
  fi

  mkdir -p "$(dirname "$HOSTS_FILE")"
  touch "$HOSTS_FILE"
  if awk 'NF && $1 !~ /^#/ { print $1 }' "$HOSTS_FILE" | grep -Fxq "$ALIAS"; then
    log "$ALIAS already exists in $HOSTS_FILE"
    return
  fi
  printf '%s\n' "$ALIAS" >> "$HOSTS_FILE"
  log "Added $ALIAS to $HOSTS_FILE"
}

update_codex_state() {
  local remote_home="$1"
  if [ "$DRY_RUN" -eq 1 ]; then
    log "dry-run: would update Codex state for $ALIAS with projects: $remote_home ${PROJECTS[*]:-}"
    return
  fi

  node - "$ALIAS" "$DISPLAY_NAME" "$remote_home" "${PROJECTS[@]}" <<'NODE'
const { existsSync, mkdirSync, readFileSync, writeFileSync } = require("node:fs");
const { dirname, join, posix } = require("node:path");
const { homedir } = require("node:os");
const { randomUUID } = require("node:crypto");

const [, , alias, displayName, remoteHome, ...projectArgs] = process.argv;
const codexHome = process.env.CODEX_HOME || join(homedir(), ".codex");
const statePath = join(codexHome, ".codex-global-state.json");

function readJson(path, fallback) {
  if (!existsSync(path)) return fallback;
  return JSON.parse(readFileSync(path, "utf8"));
}

function normalizePath(value) {
  const trimmed = String(value || "").trim();
  return trimmed.replace(/\/+$/, "") || trimmed;
}

function labelFor(path, fallback) {
  const base = posix.basename(normalizePath(path));
  return base && base !== "/" ? base : fallback;
}

function addProject(projects, project) {
  const remotePath = normalizePath(project.remotePath);
  if (!remotePath) return;
  if (projects.some((item) => normalizePath(item.remotePath) === remotePath)) return;
  projects.push({ id: randomUUID(), hostId: project.hostId, remotePath, label: project.label });
}

const state = readJson(statePath, {});
const managedKey = "codex-managed-remote-connections";
const projectsKey = "remote-projects";
state[managedKey] = Array.isArray(state[managedKey]) ? state[managedKey] : [];
state[projectsKey] = Array.isArray(state[projectsKey]) ? state[projectsKey] : [];

let connection = state[managedKey].find((item) => item.alias === alias);
const hostId = connection?.hostId || `remote-ssh-discovered:${alias}`;
if (!connection) {
  connection = {
    hostId,
    connectionAnalyticsId: randomUUID(),
    displayName,
    source: "discovered",
    alias,
    hostname: null,
    sshPort: null,
    identity: null,
  };
  state[managedKey].push(connection);
} else {
  connection.displayName = connection.displayName || displayName;
}

addProject(state[projectsKey], { hostId, remotePath: remoteHome, label: displayName });
for (const projectPath of projectArgs) {
  addProject(state[projectsKey], { hostId, remotePath: projectPath, label: labelFor(projectPath, displayName) });
}

mkdirSync(dirname(statePath), { recursive: true });
writeFileSync(statePath, `${JSON.stringify(state, null, 2)}\n`);
console.log(`Updated ${statePath}`);
NODE
}

main() {
  [ -f "$REMOTE_HELPER" ] || die "Missing remote helper: $REMOTE_HELPER"
  [ -f "$SYNC_SCRIPT" ] || die "Missing sync script: $SYNC_SCRIPT"

  log "Checking SSH alias: $ALIAS"
  ssh -G "$ALIAS" >/dev/null

  local remote_home remote_identity
  remote_home="$(remote_shell 'printf "%s" "$HOME"')"
  remote_identity="$(remote_shell 'printf "%s@%s" "$(whoami)" "$(hostname)"')"
  [ -n "$remote_home" ] || die "Could not detect remote HOME"
  log "Remote target: $remote_identity:$remote_home"

  append_host

  if [ "$DO_COPY" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      log "dry-run: would copy remote helper to $ALIAS:$remote_home/start-codex-daemon.sh"
    else
      log "Installing remote helper"
      scp "${SSH_ARGS[@]}" "$REMOTE_HELPER" "$ALIAS:$remote_home/start-codex-daemon.sh" >/dev/null
      remote_shell 'chmod +x "$HOME/start-codex-daemon.sh"'
    fi
  fi

  if [ "$DO_START" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      log "dry-run: would restart remote Codex daemon"
    else
      remote_shell '$HOME/start-codex-daemon.sh restart'
    fi
  fi

  update_codex_state "$remote_home"

  if [ "$DRY_RUN" -eq 1 ]; then
    log "dry-run: would run sync-remote-projects.mjs"
  elif [ "$DO_APPLY" -eq 1 ]; then
    node "$SYNC_SCRIPT" --apply
  else
    node "$SYNC_SCRIPT"
  fi

  log "Done"
}

main "$@"

