# codex-bridge

[English](README.md) | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="assets/logo.png" alt="codex-bridge logo" width="280">
</p>

让 Codex Desktop 使用本地或自定义 OpenAI 兼容 API provider 时，仍然可以使用 ChatGPT 认证的插件、WHAM/Chrome 插件链路、手机远控，以及多台 SSH 服务器远控。

`codex-bridge` 不分发修改后的 Codex App。它只在你的本机 patch 已安装的 Codex Desktop，复用你本机 `~/.codex/auth.json` 里的 ChatGPT 登录态来处理插件和手机远控认证，同时保留你自己的模型 provider 配置。

## 解决什么问题

很多 Codex Desktop 流程默认“当前模型 provider 就是 ChatGPT”。当你把 Codex 切到本地网关、自建服务或其他 OpenAI 兼容 API provider 后，模型调用可以正常走自定义 API，但插件 UI 和部分 ChatGPT 后台插件请求可能会显示未登录。

`codex-bridge` 把两条链路分开：

```text
插件和手机远控认证 -> ~/.codex/auth.json 里的 ChatGPT 登录态
模型推理调用       -> 你的本地/自定义 Codex provider 配置
```

## 快速开始

要求：

- macOS
- 官方 Codex Desktop 安装在 `/Applications/Codex.app`
- `codex` CLI 可用
- Node.js 和 `npx`
- 已经完成 Codex/ChatGPT 登录，并且存在 `~/.codex/auth.json`

`~/.codex/auth.json` 是正常 Codex 登录流程自动生成的。执行：

```bash
codex login
```

然后在浏览器里完成登录即可。不要手写这个文件，不要分享，也不要提交到仓库。

克隆项目：

```bash
git clone git@github.com:joytianya/codex-bridge.git
cd codex-bridge
```

运行检查：

```bash
npm test
npm run check
```

安装或更新 Codex Desktop 后执行修复：

```bash
./scripts/fix-after-update.sh
```

重启本机和远端 Codex daemon：

```bash
./scripts/restart-daemons.sh
```

添加一个 SSH 服务器到 Codex 手机远控：

```bash
./scripts/add-remote-server.sh my-server-alias /home/me/project1 /home/me/project2
```

## 常用命令

Patch 当前安装的 Codex Desktop：

```bash
./scripts/fix-after-update.sh
```

不检查 appcast，只重新 patch：

```bash
./scripts/fix-after-update.sh --skip-update
```

只把远程项目同步到 Codex App 配置：

```bash
node ./scripts/sync-remote-projects.mjs --apply
```

手动安装远端 daemon helper：

```bash
scp ./remote/start-codex-daemon.sh my-server-alias:~/start-codex-daemon.sh
ssh my-server-alias 'chmod +x ~/start-codex-daemon.sh && ~/start-codex-daemon.sh restart'
```

手动跑一次 watchdog：

```bash
./scripts/daemon-watchdog.sh
```

运行诊断：

```bash
./scripts/doctor.sh
```

## 远端主机列表

默认情况下，脚本从这里读取远端 SSH alias：

```bash
~/.config/codex-bridge/remote-hosts.txt
```

你可以手动创建，也可以让 `add-remote-server.sh` 自动追加：

```bash
mkdir -p ~/.config/codex-bridge
cp examples/remote-hosts.example.txt ~/.config/codex-bridge/remote-hosts.txt
```

## 自定义 Provider 配置

`codex-bridge` 不会覆盖你的 Codex provider 配置。你继续使用正常的：

```bash
~/.codex/config.toml
```

示例见：

```bash
examples/config.example.toml
```

核心思路是：插件认证使用 ChatGPT 登录态，模型请求继续使用你配置的 provider 和 API key。

## 安全边界

这个项目会：

- 只在本机读取 `~/.codex/auth.json`
- 不打印 access token
- 不包含或分发 patch 后的 Codex App 资源
- 不绕过账号权益或套餐检查
- 不包含私人服务器名、IP、密钥或 provider 凭证

这个项目会 patch 你本机安装的 Codex Desktop bundle。Codex Desktop 更新后，需要重新执行：

```bash
./scripts/fix-after-update.sh
```

## 文档

- [项目目标](docs/PROJECT_GOAL.md)
- [架构说明](docs/ARCHITECTURE.md)
- [远端服务器](docs/REMOTE_SERVERS.md)
- [安全说明](docs/SECURITY.md)

## 状态

这是从一个已验证的本地配置中抽取出来的早期开源版本。Codex Desktop bundle 结构变化后，可能需要更新 patch pattern。
