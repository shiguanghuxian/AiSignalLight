# AiSignalLight

macOS 刘海屏 AI 工作状态指示灯。应用会在刘海下方显示一条低高度的红黄绿横条灯，点击横条可打开状态、样式和 Hook 配置信息。

菜单栏图标和刘海横条打开的是同一个设置窗口。设置窗口支持自动、中文和 English 三种语言模式。首次使用时可在窗口里的“连接 Agent”区域一键安装 Codex 或 Claude Code Hook；安装会合并已有配置，并在首次写入前创建 `.ai-signal-light.bak` 备份。

应用显示名支持系统语言本地化：中文系统显示 `AI 状态灯`，英文系统显示 `AI Signal Light`。

## 灯语

| 状态 | 显示 | 含义 |
| --- | --- | --- |
| `idle` | 绿条常亮 | Agent 空闲 |
| `working` | 绿、黄、红慢循环 | Agent 正在思考、用工具或测试 |
| `attention` / `done` | 黄条闪烁 | 需要你方便时查看 |
| `permission` / `blocked` | 红条闪烁 | 需要立即授权、排障或继续 |
| `off` | 全灭 | 手动关闭 |

## 运行

```bash
./script/build_and_run.sh
```

构建脚本会生成：

- `dist/AiSignalLight.app`

开发用 CLI 入口保留为 `./scripts/aisignalctl`，发布时不会作为独立文件随包分发。

## 打包

```bash
./script/package_app.sh
```

默认会构建 release 版本，并输出：

- `dist/release/AiSignalLight.app`
- `dist/AiSignalLight-release.zip`

图标源文件在 `Resources/AppIcon.png`，构建和打包脚本会自动生成 `Resources/AppIcon.icns` 并写入 app bundle。
Hook 使用的 `aisignalctl` helper 会内置在 `.app` 里，不需要单独发布或复制。

## Xcode 构建与 App Store 上传

项目同时提供 XcodeGen 配置，正式上架建议走 Xcode Archive，而不是手工 zip 包。

```bash
./script/generate_xcode_project.sh
open AiSignalLight.xcodeproj
```

如果本机没有 `xcodegen`，先运行 `brew install xcodegen`。

在 Xcode 里选择 `AiSignalLight` scheme，然后：

1. 打开 target `AiSignalLight` 的 Signing & Capabilities，选择你的 Apple Developer Team。
2. 确认 App Sandbox 和 App Groups 可用，并在 Apple Developer 后台创建/绑定 `group.com.shiguanghuxian.AiSignalLight`。
   主 App ID `com.shiguanghuxian.AiSignalLight` 和 helper App ID `com.shiguanghuxian.AiSignalLight.aisignalctl` 都需要启用这个 App Group。
3. 选择 `Product > Archive`。
4. 在 Organizer 里选择 `Distribute App > App Store Connect` 上传。

Xcode 工程包含主 App、`AiSignalLightCore`、测试 target，以及内置 helper target `aisignalctl`。Archive 产物应为：

```text
Products/Applications/AiSignalLight.app
```

helper 会被构建并复制到：

```text
AiSignalLight.app/Contents/MacOS/aisignalctl
```

如果 Xcode 仍报旧的 `Localizable.strings` 或 `.lproj` 写入路径错误，请先执行 `Product > Clean Build Folder`，或删除该项目的 DerivedData 后重新 Archive。
如果自动签名提示 `aisignalctl` provisioning 或 App Group 权限问题，请检查 Apple Developer 后台的 helper App ID 是否也启用了同一个 App Group。

发布前建议检查 app bundle 的本地化名称：

- 中文系统应显示 `AI 状态灯`
- 英文系统应显示 `AI Signal Light`
- Archive 产物内应包含 `Contents/Resources/en.lproj/InfoPlist.strings` 和 `Contents/Resources/zh-Hans.lproj/InfoPlist.strings`

## CLI

```bash
./scripts/aisignalctl list
./scripts/aisignalctl play working
./scripts/aisignalctl codex-hook PreToolUse
./scripts/aisignalctl status
```

应用窗口里的 Hook 按钮会自动写入：

- Codex：`~/.codex/hooks.json`，并开启 `~/.codex/config.toml` 的 `codex_hooks`
- Claude Code：`~/.claude/settings.json`

为兼容 Mac App Store 沙盒，首次安装 Hook 时应用会要求你显式选择 `.codex` 或 `.claude` 配置目录，然后再写入对应文件。

## App Store 准备

项目提供发布用 entitlements：

- `Entitlements/AiSignalLight.entitlements`
- `Entitlements/aisignalctl.entitlements`

本地 release 包默认仍是未正式签名的调试/分发预览产物。准备 App Store 正式发布时，推荐使用上面的 Xcode Archive 流程。下面的脚本保留给本地 zip、签名排查或非 App Store 分发预览：

```bash
./script/package_app.sh --release --no-archive
APP_STORE_SIGN_IDENTITY="Apple Distribution: Your Name (TEAMID)" ./script/sign_app_store.sh
```

签名后建议检查：

```bash
codesign -dvvv --entitlements :- dist/release/AiSignalLight.app
codesign -dvvv --entitlements :- dist/release/AiSignalLight.app/Contents/MacOS/aisignalctl
codesign --verify --deep --strict --verbose=2 dist/release/AiSignalLight.app
```

App Store Connect 仍需要准备中英文应用名、描述、关键词、截图、隐私政策 URL、分类和版本号。

App Store 页面名称和二进制包内的 `InfoPlist.strings` 是两套配置。上架时请在 App Store Connect 里添加英文和 `Chinese (Simplified)` 本地化元数据：

- App Name：中文 `AI 状态灯`，英文 `AI Signal Light`
- 每种语言分别填写副标题、描述、关键词、支持 URL、隐私政策 URL、截图和审核说明
- Primary Language 默认建议使用 `English (U.S.)`，简体中文作为本地化；如果主要市场是中国大陆，可以把 `Chinese (Simplified)` 设为主语言

TestFlight 下载后，建议在中文系统里检查 Finder、Launchpad、活动监视器和应用菜单中的名称是否显示为 `AI 状态灯`。

默认状态文件在：

```text
~/Library/Application Support/AiSignalLight/state.json
```

可通过环境变量覆盖：

```bash
export AISIGNAL_STATE_DIR=/path/to/state-dir
```
