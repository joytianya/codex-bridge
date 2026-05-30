# Architecture

`codex-bridge` is a local companion toolkit. It does not replace Codex Desktop, Codex CLI, ChatGPT, or your model gateway.

## Control Flow

```text
ChatGPT mobile
  -> ChatGPT remote-control service
  -> Codex app-server daemon on Mac or SSH host
  -> local filesystem/project
  -> configured Codex model provider
```

## Plugin Auth Flow

Codex Desktop plugin UI needs ChatGPT account metadata and WHAM request headers. When the active model provider is custom, those checks can fail even if the user has a valid ChatGPT login in `~/.codex/auth.json`.

The patcher changes local app code so plugin auth can fall back to that local login file:

```text
plugin account/read failed or incomplete
  -> read ~/.codex/auth.json locally
  -> derive account metadata from token claims
  -> return plugin-compatible ChatGPT account shape
```

For WHAM routes:

```text
request to chatgpt.com/backend-api/wham/*
  -> read ~/.codex/auth.json locally
  -> add Authorization and account headers
```

Model calls are not redirected by the patcher.

## Remote Server Flow

Each remote SSH server runs:

```bash
~/start-codex-daemon.sh
```

That script starts or restarts:

```bash
codex app-server daemon
```

The daemon registers with ChatGPT remote control. The phone talks to ChatGPT, not directly to SSH.

## Local State Files

Codex Desktop remote project state is managed through:

```bash
~/.codex/.codex-global-state.json
~/.codex/codex-app/config.json
```

`sync-remote-projects.mjs` writes the app config and can ask Codex Desktop to apply it via:

```text
codex://codex-app/apply-config
```

