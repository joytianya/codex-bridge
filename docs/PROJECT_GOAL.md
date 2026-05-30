# Project Goal

## One-Sentence Goal

Build an open-source toolkit that lets users run Codex Desktop with a local or custom API provider while still using ChatGPT-authenticated plugins, Chrome/WHAM-backed plugin flows, mobile remote control, and multiple SSH remote servers.

## Problem

Official Codex Desktop builds work well when the active account/provider is ChatGPT. But many users want to run models through a local API, self-hosted gateway, or OpenAI-compatible custom provider.

In that setup, two things tend to break:

1. Plugin UI and plugin runtime logic may treat the user as not signed in to ChatGPT because the active model provider is not `chatgpt`.
2. Mobile remote control and remote SSH project lists are hard to keep stable across Mac, phone, and remote servers.

The local proof-of-concept solved this by:

- Reusing the existing `~/.codex/auth.json` ChatGPT login state for plugin/WHAM authentication.
- Keeping model calls pointed at a custom API provider.
- Restarting and watching Codex daemons on Mac and remote servers.
- Syncing SSH remote project definitions into Codex App config.
- Adding repeatable scripts for new remote servers.

This project extracts that work into a reusable, sanitized, open-source form.

## Target Users

- Developers using Codex Desktop with a custom OpenAI-compatible API provider.
- Users whose plugins are disabled because Codex Desktop does not see a ChatGPT provider login.
- Users who want ChatGPT mobile to control their Mac and multiple remote SSH servers.
- Users who need repeatable setup scripts after Codex Desktop updates.

## Core Principle

Separate the two concerns:

```text
Plugin and mobile remote authentication -> ChatGPT login state
Model inference calls                    -> user-selected local/custom API provider
```

The toolkit should not force model calls back to ChatGPT just to make plugins work.

## MVP Capabilities

1. Patch Codex Desktop plugin auth gates.
   - Detect the installed Codex.app bundle.
   - Extract `app.asar`.
   - Apply minimal known-source patches.
   - Repack and re-sign locally.
   - Never ship patched proprietary assets.

2. Reuse local ChatGPT auth safely.
   - Read `~/.codex/auth.json` only on the user's machine.
   - Derive account metadata needed by plugin UI.
   - Add WHAM request headers for ChatGPT backend calls.
   - Avoid logging access tokens.

3. Keep custom API provider intact.
   - Preserve `~/.codex/config.toml`.
   - Support `CODEX_API_KEY`, `GACCODE_API_KEY`, or user-defined provider env names.
   - Document provider setup without hardcoding private keys or private endpoints.

4. Manage remote-control daemons.
   - Restart local Mac Codex daemon.
   - Install/start a remote `~/start-codex-daemon.sh` helper.
   - Verify daemon status and active remote-control connection.
   - Support direct `:443` and proxy `127.0.0.1:7890` connection patterns.

5. Add remote SSH servers repeatably.
   - Accept an SSH alias.
   - Verify passwordless SSH.
   - Copy the remote daemon helper.
   - Add remote project paths.
   - Sync Codex App config.
   - Add the alias to the watchdog/restart host list.

6. Provide update recovery.
   - After Codex Desktop updates, reapply patches.
   - Kill stale plugin kernel processes when needed.
   - Run diagnostics.
   - Restart daemons.

## Non-Goals

- Do not distribute modified Codex.app files or extracted proprietary assets.
- Do not bypass paid access, plan checks, or account entitlement checks.
- Do not store or publish user tokens, API keys, SSH hostnames, or private server names.
- Do not require users to use a specific custom provider.
- Do not replace official Codex login flows if they become available.
- Do not promise compatibility with every Codex Desktop release without pattern tests.

## Open-Source Boundaries

The repository should contain:

- Patch logic that runs locally against a user-installed app.
- Pattern tests using synthetic/minified fixture snippets.
- Setup scripts with placeholders.
- Documentation for provider config, remote hosts, and troubleshooting.

The repository should not contain:

- `auth.json`
- API keys
- Real server IPs
- Private SSH aliases
- Patched `app.asar`
- Extracted Codex Desktop source bundles
- Personal paths beyond examples

## Proposed Project Structure

```text
codex-bridge/
  README.md
  docs/
    PROJECT_GOAL.md
    ARCHITECTURE.md
    REMOTE_SERVERS.md
    SECURITY.md
  scripts/
    patch-codex-desktop.mjs
    fix-after-update.sh
    add-remote-server.sh
    restart-daemons.sh
    daemon-watchdog.sh
    sync-remote-projects.mjs
  remote/
    start-codex-daemon.sh
  tests/
    patch-fixtures/
    patch-codex-desktop.test.mjs
  examples/
    config.example.toml
    remote-hosts.example.txt
    launchagents/
```

## Success Criteria

MVP is successful when a fresh user can:

1. Install official Codex Desktop.
2. Log in through normal Codex/ChatGPT auth so `~/.codex/auth.json` exists.
3. Configure a custom API provider for model calls.
4. Run one local script to patch/repack Codex Desktop.
5. Open Codex Desktop and see plugins available instead of blocked by ChatGPT sign-in UI.
6. Add one SSH server by alias with one command.
7. See that server and selected project paths in ChatGPT mobile remote-control UI.
8. Restart or recover Mac and remote daemons with one command.
9. Re-run the update recovery script after a Codex Desktop update.

## Verification Strategy

Use tests before relying on live app patching:

- Unit tests for patch patterns using synthetic JS fixtures.
- Idempotency tests: running the patch twice should not double-inject helpers.
- Safety tests: missing patterns should fail clearly and not corrupt app bundles.
- Shell syntax checks for all scripts.
- Dry-run mode for remote-server onboarding.

Manual verification:

- `codex app-server daemon version`
- `~/start-codex-daemon.sh status` on remote hosts
- `ss -tnp | grep codex` on Linux remotes
- Codex Desktop plugin page loads without sign-in gate
- ChatGPT mobile remote list shows Mac and remote projects

## Main Risks

1. Codex Desktop bundle changes.
   - Mitigation: fixture tests, version detection, clear pattern-not-found errors.

2. Sensitive token handling.
   - Mitigation: never log token values; only read `auth.json` locally; document risks.

3. Open-source legal ambiguity around app patching.
   - Mitigation: ship patcher source only, never modified assets; include clear user-owned local patching language.

4. Remote networking differences.
   - Mitigation: support both direct outbound TLS and proxy/tunnel mode.

5. Private local assumptions leaking into project.
   - Mitigation: replace provider/server-specific values with examples and environment variables.

## First Milestone

Create a sanitized repository skeleton from the working local scripts:

1. Copy scripts into `scripts/` and `remote/`.
2. Replace personal paths with configurable variables.
3. Replace private hostnames and provider names with examples.
4. Add dry-run mode to onboarding scripts.
5. Add patch fixture tests.
6. Write setup docs.

Definition of done:

- `bash -n` passes for shell scripts.
- Node tests pass for patch logic.
- README explains the problem, safety boundary, and quick start.
- No private keys, tokens, IPs, or personal aliases are present.

## Second Milestone

Make it usable by another developer:

1. Add installer script.
2. Add LaunchAgent templates.
3. Add `doctor` command for local diagnostics.
4. Add update recovery command.
5. Add remote server onboarding command.

Definition of done:

- A new user can run the documented quick start on macOS.
- Failure messages say exactly what is missing.
- Remote host list and project list are configurable.
