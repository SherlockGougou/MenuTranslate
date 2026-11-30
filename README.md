# MenuTranslate

**菜单栏里的随手翻译器。输入，按 Return，直接粘贴。**

MenuTranslate 是一个常驻 macOS 菜单栏的轻量翻译工具。它连接你选择的翻译端点，支持 OpenAI Chat Completions、OpenAI Responses、Anthropic Messages 和 Gemini generateContent 四种文本协议；成功翻译后自动把译文写入剪贴板，并可在本机保存最近 50 条可复制的翻译历史。

[![CI](https://github.com/SherlockGougou/MenuTranslate/actions/workflows/ci.yml/badge.svg)](https://github.com/SherlockGougou/MenuTranslate/actions/workflows/ci.yml)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-111111?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://www.swift.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

> 当前源码版本为 `0.2.0`。已发布构建的签名、公证状态和安装说明以 [GitHub Releases](https://github.com/SherlockGougou/MenuTranslate/releases) 为准。界面截图使用本地 mock 服务，不包含真实密钥或个人翻译内容。

<p align="center">
  <img src="docs/images/translation-panel.png" width="420" alt="MenuTranslate 翻译面板，显示英文原文、中文译文和已复制状态">
</p>

## 功能

- **极短路径**：点击菜单栏图标或按 `⌘⇧T`，输入文本，按 Return 翻译；成功后自动复制，按 Esc 关闭。
- **自带模型**：配置自定义端点和响应类型，支持 OpenAI Chat、OpenAI Responses、Anthropic、Gemini；快速选择按 DeepSeek、GLM、OpenAI、Anthropic、Gemini 排列，并保留自定义端点入口，也可使用团队网关或本机服务。
- **更新与源码**：启动后按 24 小时间隔检查 GitHub Releases，也可在关于页手动检查；关于页、应用菜单和菜单栏右键菜单可直接打开 GitHub 仓库。
- **本机优先**：API Key 存入 macOS Keychain；不读取后台剪贴板，不启用遥测、账号或远程同步。
- **近期历史**：成功翻译只在本机保存最近 50 条，空输入时直接显示最近两条，一键复制，随时可清空。
- **翻译偏好**：为每个目标语言独立保存自然、正式、简洁、技术四种预设，或最多 1,000 字符的自定义要求。
- **原生体验**：无 Dock 图标，支持键盘操作、输入法组合态保护、RTL 译文排版、Liquid Glass 侧栏（macOS 26+）和开机启动状态。

## 界面

最近翻译和翻译服务设置：

<p align="center">
  <img src="docs/images/translation-history.png" width="420" alt="MenuTranslate 最近翻译界面">
</p>

<p align="center">
  <img src="docs/images/settings.png" width="740" alt="MenuTranslate 翻译服务设置界面">
</p>

## 快速开始

### 环境

- macOS 13 Ventura 或更高版本
- Xcode 27 或更高版本
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

```bash
brew install xcodegen
git clone https://github.com/SherlockGougou/MenuTranslate.git
cd MenuTranslate
./script/build_and_run.sh
```

脚本会执行 `xcodegen generate`、构建 Debug 应用并启动。

```bash
./script/build_and_run.sh --verify
./script/build_and_run.sh --logs
```

### 无需 API Key 的本地试跑

仓库包含一个 OpenAI 兼容的本地 mock：

```bash
python3 script/mock_openai_server.py
```

首次启动或“设置 → 翻译服务”中填写：

- **响应类型**：OpenAI
- **API 地址**：`http://127.0.0.1:8765/v1`
- **模型**：`mock-model`，或点击“获取模型”后选择
- **API Key**：留空

保存配置后，从菜单栏打开翻译面板即可走通“输入 → Return → 自动复制”的完整流程。

## 使用方式

1. 点击菜单栏图标或按 `⌘⇧T` 打开翻译面板。
2. 输入或粘贴文本，按 Return；成功译文会显示并自动复制。
3. 按 `⌘,` 打开设置；在“翻译服务”中选择与端点一致的响应类型，在“翻译偏好”中切换语言或配置语气。
4. 输入为空时可直接复制最近两条译文，或进入“历史”查看全部记录。
5. 按 Esc 关闭面板；请求进行中按 Esc 会先取消请求，不会复制结果。

远程端点必须使用 HTTPS；`localhost`、`127.0.0.1` 和 `::1` 允许 HTTP。OpenAI、Responses 使用 Bearer；Anthropic 使用 `x-api-key` 与 `anthropic-version`；Gemini 使用 `x-goog-api-key`。应用会拒绝 HTTP 重定向，并在端点 origin 变化后要求重新输入 API Key，避免把旧密钥发送到新地址。

完整协议地址会被归一化为 Base URL 后重新生成请求路径；切换响应类型不会重复嵌套 `/chat/completions`、`/responses` 或 `/messages`。System One 是结构化决策协议，不返回译文，因此不作为翻译协议提供。

## 安全与隐私

- 应用在翻译、测试连接和获取模型时连接你配置的端点；启动后最多每 24 小时检查一次 GitHub Releases，手动检查不受限制。
- API Key 存入 Keychain；不写入 `UserDefaults`、日志或仓库。
- 翻译历史存入本机 `UserDefaults`，最多 50 条，数据为明文，可随时清空。
- 成功译文会写入系统剪贴板；应用不在后台读取或监听剪贴板。
- 更新检查只访问 GitHub Releases API，不发送原文、译文、API Key、历史或配置；GitHub 可看到请求来源 IP 和版本 User-Agent。应用不包含遥测、远程崩溃上报、账号或云同步。

完整说明见 [PRIVACY.md](PRIVACY.md)，安全问题请按 [SECURITY.md](SECURITY.md) 私密报告。

## 工程结构

| 路径 | 职责 |
| --- | --- |
| `MenuTranslate/App/` | App 生命周期、菜单栏状态项、弹出面板和设置窗口 |
| `MenuTranslate/Models/` | 配置、语言、偏好、错误与历史记录 |
| `MenuTranslate/Services/` | 多协议网络请求、端点校验、响应解析、更新检测、提示词、Keychain、剪贴板和登录项 |
| `MenuTranslate/Stores/` | `UserDefaults` 持久化与可观察状态 |
| `MenuTranslate/ViewModels/` | `@MainActor` 流程编排与请求竞态处理 |
| `MenuTranslate/Views/` | SwiftUI 界面与少量 AppKit 互操作 |
| `MenuTranslateTests/` | XCTest 单元测试和 fake 依赖 |

项目只使用 Apple 系统框架，没有第三方运行时依赖。更完整的请求流、端点安全和持久化说明见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。产品行为以 [PRD.md](PRD.md) 为准。

## 开发与测试

```bash
./script/test.sh
```

当前共有 131 个 XCTest 用例，覆盖四种协议的端点规范化、请求与响应解析、配置与密钥变更、Keychain、登录项状态、翻译偏好、历史持久化、更新检测、供应商预设顺序、提示词、取消和迟到响应隔离。CI 在 GitHub 官方 `xcode-27` runner 上使用 Xcode 27.2 执行同一脚本。

工程配置以 `project.yml` 为准。修改构建目标或 Info.plist 配置后运行 `xcodegen generate`，不要手工编辑生成的 `MenuTranslate.xcodeproj`。

## 已知限制

- 已发布构建的签名、公证与 Gatekeeper 状态以对应 GitHub Release 说明为准；新功能需重新构建发布后才会进入安装包。
- 界面目前只有简体中文；OCR、划词、文档翻译、收藏、搜索和跨设备同步不在当前范围。
- Liquid Glass 侧栏需要 macOS 26+；macOS 13–15 使用材质回退，但未在每种系统版本上完成逐项人工验收。
- 尚未在 Intel Mac 上完成运行验证。
- 不同端点和网关对提示词、模型列表、鉴权头与响应格式的遵循程度可能不同；真实提供商兼容性需要按所用服务单独确认。
- System One 是结构化决策协议，不产生翻译文本，当前不支持；Gemini 模型列表暂不处理分页。

## 参与贡献

欢迎提交 Bug、文档修正和符合产品范围的改进。开始前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 和 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。安全漏洞请不要公开提交，使用 [SECURITY.md](SECURITY.md) 中的私密报告入口。

## 许可证

本项目使用 [MIT License](LICENSE)。
