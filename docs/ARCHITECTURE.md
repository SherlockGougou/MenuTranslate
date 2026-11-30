# 架构说明

MenuTranslate 是单进程 macOS 菜单栏应用，只依赖 Apple 系统框架。工程由 XcodeGen 生成，`project.yml` 是构建设置的源文件。

## 模块分工

| 路径 | 职责 |
| --- | --- |
| `MenuTranslate/App/` | App 生命周期、状态栏入口、弹出面板与设置窗口控制 |
| `MenuTranslate/Models/` | 配置、语言、偏好、错误和历史记录等值类型 |
| `MenuTranslate/Services/` | 网络、端点解析、响应解析、提示词、Keychain、剪贴板和登录项 |
| `MenuTranslate/Stores/` | `UserDefaults` 持久化与可观察状态 |
| `MenuTranslate/ViewModels/` | `@MainActor` 流程编排、草稿/保存状态和请求竞态处理 |
| `MenuTranslate/Views/` | SwiftUI 界面；少量 AppKit 互操作保留在小范围适配层 |
| `MenuTranslateTests/` | XCTest 单元测试与 fake 依赖 |

## 翻译流程

```mermaid
sequenceDiagram
    actor User
    participant Panel as TranslationPanelView
    participant VM as TranslationViewModel
    participant Activity as ActivityCoordinator
    participant Keychain as KeychainSecretStore
    participant Service as OpenAICompatibleService
    participant History as TranslationHistoryStore
    participant Pasteboard as SystemPasteboardWriter

    User->>Panel: 输入文本并按 Return
    Panel->>VM: submit()
    VM->>VM: 快照目标语言、偏好与已保存配置
    VM->>Activity: start(.translation)
    VM->>Keychain: load()
    VM->>Service: translate(...)
    Service-->>VM: 译文或分类错误
    VM->>Activity: isActive(token)
    VM->>History: record(成功结果)
    VM->>Pasteboard: copy(译文)
    VM-->>Panel: 展示译文、复制状态或错误
```

几个关键约束：

- `ActivityCoordinator` 同时只允许一个翻译、连接测试或模型列表请求。
- 请求使用提交时的目标语言、偏好和配置快照，避免用户切换设置后混入新状态。
- 完成时必须校验 activity token，迟到或已取消的响应不得写历史、剪贴板或界面。
- 失败和取消保留原文，不覆盖剪贴板，也不产生历史记录。
- 请求进行中不仅禁用翻译面板控件，也禁用设置窗口里会改变请求语义的控件。

## 服务配置

`SettingsViewModel` 区分已保存配置与表单草稿。保存前不会改变当前生效配置；保存计划由 `ServiceConfigurationSavePlanner` 生成，以保证地址、模型和密钥变更原子应用。

- 端点由 `EndpointResolver` 规范化，可接受 Base URL 或完整 `/chat/completions` 地址。
- 远程主机必须使用 HTTPS，`localhost`、`127.0.0.1` 和 `::1` 允许 HTTP。
- URL 中不允许嵌入用户名、密码或 fragment。
- `NoRedirectSessionDelegate` 拒绝 HTTP 重定向，避免密钥被转发到未授权主机。
- 修改端点 origin 后，旧 Keychain 密钥不会自动复用；用户必须重新输入或显式删除。
- 模型列表请求是用户主动触发的可选操作，不自动保存到配置。

## 数据与隐私

- API Key：Keychain，service 为应用 bundle identifier。
- 服务配置、目标语言和偏好：`UserDefaults`。
- 翻译历史：`UserDefaults["translation.history"]`，最多 50 条，明文保存，可清空。
- 剪贴板：只写入成功译文，不在后台读取。
- 无遥测、账号、远程同步或自动更新。

详细行为见 [PRIVACY.md](../PRIVACY.md)。

## 测试边界

测试不访问真实 API，不写入生产 Keychain。`TranslationViewModelTests` 与 `SettingsViewModelTests` 使用 fake service、fake secret store 和 fake pasteboard 覆盖成功、失败、取消、迟到响应和清空历史等路径；网络测试使用 `URLProtocol` 类 fake 验证请求构造和响应映射。

```bash
./script/test.sh
```

CI 使用 GitHub 官方 `xcode-27` runner，选择 Xcode 27.2 后执行同一测试脚本。
