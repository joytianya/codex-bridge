# Security

## Sensitive Files

Do not commit:

- `~/.codex/auth.json`
- API keys
- SSH private keys
- real server IPs or private hostnames
- patched `app.asar`
- extracted Codex Desktop app files

## Token Handling

The patch reads `~/.codex/auth.json` locally to obtain ChatGPT auth data needed by plugin and WHAM requests.

Rules:

- Tokens are never printed intentionally.
- Tokens are never copied into repository files.
- The patcher runs locally against the user's installed app.
- Users should re-run the patcher after app updates.

## Legal Boundary

This repository contains patching logic and tests only. It does not distribute modified OpenAI/Codex assets.

Use it only on an app installation and account you are allowed to use.

