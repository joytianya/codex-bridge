# Remote Servers

## Add A Server

First configure SSH:

```sshconfig
Host my-server-alias
  HostName 203.0.113.10
  User me
  IdentityFile ~/.ssh/id_ed25519
```

Verify non-interactive login:

```bash
ssh -o BatchMode=yes my-server-alias 'hostname'
```

Add it to Codex remote control:

```bash
./scripts/add-remote-server.sh my-server-alias /home/me/project
```

## Host List

Remote daemon scripts read:

```bash
~/.config/codex-bridge/remote-hosts.txt
```

One SSH alias per line:

```text
my-server-alias
another-server
```

## Remote Helper

The remote helper is installed to:

```bash
~/start-codex-daemon.sh
```

Common commands on the remote host:

```bash
~/start-codex-daemon.sh status
~/start-codex-daemon.sh restart
~/start-codex-daemon.sh stop
```

If the host needs a proxy, create your own `~/proxy_config.sh`; the helper will source it with `on` when present.

