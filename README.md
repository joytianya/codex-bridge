# codex-bridge

[English](README.md) | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="assets/logo.png" alt="codex-bridge logo" width="280">
</p>

Use Codex Desktop with a local or custom OpenAI-compatible API provider while keeping ChatGPT-authenticated plugins, WHAM/Chrome plugin flows, mobile remote control, and SSH remote servers working.

`codex-bridge` does not ship a modified Codex app. It patches your locally installed Codex Desktop bundle on your machine, reuses your existing `~/.codex/auth.json` ChatGPT login state for plugin/mobile authentication, and leaves model calls pointed at your configured provider.

## What It Fixes

Many Codex Desktop workflows assume the active model provider is ChatGPT. If you switch Codex to a local gateway or custom API provider, the app can still run models, but plugin UI and some ChatGPT-backed plugin routes may look signed out.

`codex-bridge` separates the two paths:

```text
Plugin and mobile remote auth -> ChatGPT login in ~/.codex/auth.json
Model inference calls         -> your local/custom Codex provider config
```

## Quick Start

Requirements:

- macOS
- Official Codex Desktop installed at `/Applications/Codex.app`
- Codex CLI available as `codex`
- Node.js and `npx`
- A valid Codex/ChatGPT login so `~/.codex/auth.json` exists

`~/.codex/auth.json` is created by the normal Codex login flow. Run:

```bash
codex login
```

Then complete the browser login. Do not create this file manually, share it, or commit it.

Clone and enter the project:

```bash
git clone git@github.com:joytianya/codex-bridge.git
cd codex-bridge
```

Run checks:

```bash
npm test
npm run check
```

Patch Codex Desktop after install or update:

```bash
./scripts/fix-after-update.sh
```

Restart local and remote Codex daemons:

```bash
./scripts/restart-daemons.sh
```

Add an SSH server to Codex mobile remote control:

```bash
./scripts/add-remote-server.sh my-server-alias /home/me/project1 /home/me/project2
```

## Common Commands

Patch the installed Codex Desktop app:

```bash
./scripts/fix-after-update.sh
```

Patch without checking the appcast:

```bash
./scripts/fix-after-update.sh --skip-update
```

Only sync remote projects into Codex App config:

```bash
node ./scripts/sync-remote-projects.mjs --apply
```

Install the remote daemon helper manually:

```bash
scp ./remote/start-codex-daemon.sh my-server-alias:~/start-codex-daemon.sh
ssh my-server-alias 'chmod +x ~/start-codex-daemon.sh && ~/start-codex-daemon.sh restart'
```

Run the watchdog once:

```bash
./scripts/daemon-watchdog.sh
```

Run diagnostics:

```bash
./scripts/doctor.sh
```

## Remote Host List

By default, scripts read remote SSH aliases from:

```bash
~/.config/codex-bridge/remote-hosts.txt
```

Create it manually or let `add-remote-server.sh` append to it:

```bash
mkdir -p ~/.config/codex-bridge
cp examples/remote-hosts.example.txt ~/.config/codex-bridge/remote-hosts.txt
```

## Custom Provider Config

`codex-bridge` does not overwrite your Codex provider config. You keep using your normal `~/.codex/config.toml`.

See:

```bash
examples/config.example.toml
```

The important idea is that plugin authentication uses ChatGPT login state, while model requests continue to use your configured provider and API key.

## Safety Boundaries

This project:

- Reads `~/.codex/auth.json` locally only.
- Never prints access tokens.
- Does not include or distribute patched Codex app assets.
- Does not bypass account entitlement checks.
- Does not include private server names, IPs, keys, or provider credentials.

This project does patch your local Codex Desktop bundle. Re-run `./scripts/fix-after-update.sh` after Codex Desktop updates.

## Documentation

- [Project goal](docs/PROJECT_GOAL.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Remote servers](docs/REMOTE_SERVERS.md)
- [Security](docs/SECURITY.md)

## Status

Early open-source extraction from a working local setup. Expect Codex Desktop bundle changes to require patch pattern updates.
