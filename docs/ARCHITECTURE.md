# 架构说明

MenuTranslate 是单进程 macOS 菜单栏应用，只依赖 Apple 系统框架。工程由 XcodeGen 生成，`project.yml` 是构建设置的源文件。

## 模块分工

| 路径 | 职责 |
| --- | --- |
| `MenuTranslate/App/` | App 生命周期、状态栏入口、弹出面板与设置窗口控制 |
| `MenuTranslate/Models/` | 配置、语言、偏好、错误和历史记录等值类型 |
| `MenuTranslate/Services/` | 多协议网络请求、端点解析、协议响应解析、更新检测、提示词、Keychain、剪贴板和登录项 |
| `MenuTranslate/Stores/` | `UserDefaults` 持久化与可观察状态 |
| `MenuTranslate/ViewModels/` | `@MainActor` 流程编排、草稿/保存状态、请求竞态和更新检查状态 |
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
    participant Service as RemoteTranslationService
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

## 协议适配

`ServiceAPIFormat` 持久化四种文本协议；`RemoteTranslationService` 按当前格式构造请求，`TranslationResponseParser` 分派到对应解析器：

| 类型 | 请求构造 | 响应解析 |
| --- | --- | --- |
| OpenAI | `/chat/completions`，Bearer | `choices[0].message.content`，兼容文本分段 |
| Responses | `/responses`，Bearer，`instructions` + `input` + `store:false` | `output[].content[].output_text`，兼容顶层 `output_text` |
| Anthropic | `/messages`，`x-api-key` + `anthropic-version`，兼容 Bearer | `content[].text`，忽略 thinking/refusal 之外的块 |
| Gemini | `/models/{model}:generateContent`，`x-goog-api-key` | `candidates[0].content.parts[].text`，忽略 thought part |

所有协议共享 HTTP 状态映射、2 MiB 响应上限、30 秒翻译超时、15 秒测试/模型列表超时、重定向拒绝和空/截断/过滤判定。System One 是结构化决策协议，不返回译文，因此没有适配器或 UI 选项。

## 服务配置

`SettingsViewModel` 区分已保存配置与表单草稿。保存前不会改变当前生效配置；保存计划由 `ServiceConfigurationSavePlanner` 生成，以保证地址、模型和密钥变更原子应用。

- 端点由 `EndpointResolver` 按当前 `ServiceAPIFormat` 规范化，保存 Base URL；可接受 Base URL 或完整协议地址，并移除旧协议路径后重新生成请求路径。
- 远程主机必须使用 HTTPS，`localhost`、`127.0.0.1` 和 `::1` 允许 HTTP。
- URL 中不允许嵌入用户名、密码或 fragment；名称匹配 `key`、`api_key`、`api-key`、`access_token` 的非空查询参数会被拒绝。
- `NoRedirectSessionDelegate` 拒绝 HTTP 重定向，避免原文和鉴权头被转发到未授权主机。
- 修改端点 origin 后，旧 Keychain 密钥不会自动复用；用户必须重新输入或显式删除。
- 响应类型随 `service.apiFormat` 持久化；修改路径、查询参数或响应类型不要求重新输入密钥。
- 模型列表请求是用户主动触发的可选操作，按响应类型鉴权；OpenAI/Responses/Anthropic 读取 `data[].id`，Gemini 读取 `models[].name` 并去掉 `models/` 前缀。

## 更新检测

```mermaid
sequenceDiagram
    participant App as AppDelegate
    participant Controller as UpdateCheckController
    participant Service as GitHubUpdateService
    participant GitHub as GitHub Releases API
    participant About as SettingsAboutSection

    App->>Controller: checkIfNeeded()
    Controller->>Controller: 读取 update.lastCheckedAt 并判断 24 小时
    Controller->>Service: latestRelease()
    Service->>GitHub: GET /releases/latest
    GitHub-->>Service: tag_name / html_url / draft / prerelease
    Service-->>Controller: AppRelease?
    Controller->>Controller: SemVer 比较并更新状态
    About-->>Controller: 用户手动 check()
```

- `GitHubUpdateService` 只访问 `api.github.com`，超时 15 秒、响应上限 2 MiB、拒绝重定向，不发送凭据或用户文本。
- 404 表示尚无发布；draft/prerelease 忽略；标签必须是语义版本。
- 检查开始即写入 `update.lastCheckedAt`；失败后 24 小时内的自动检查被节流，用户仍可手动重试。
- 发现更新只调用系统浏览器打开 Release；不下载、不安装、不执行脚本。
- 关于页展示状态和 GitHub 仓库入口；应用菜单与菜单栏右键菜单也可打开仓库。

## 数据与隐私

- API Key：Keychain，service 为应用 bundle identifier。
- 服务配置（含 `service.apiFormat`）、目标语言和偏好：`UserDefaults`。
- 翻译历史：`UserDefaults["translation.history"]`，最多 50 条，明文保存，可清空。
- 更新检查时间：`UserDefaults["update.lastCheckedAt"]`，只用于节流。
- 剪贴板：只写入成功译文，不在后台读取。
- 更新检查请求不包含用户内容；GitHub 可见来源 IP 和版本 User-Agent。应用无遥测、账号、远程同步，也不自动下载或安装更新。

详细行为见 [PRIVACY.md](../PRIVACY.md)。

## 测试边界

测试不访问真实 API，不写入生产 Keychain。`TranslationProtocolTests` 覆盖四种协议的请求体、鉴权头和响应解析；`UpdateCheckTests` 覆盖 SemVer、GitHub JSON、404、节流和错误状态；`TranslationViewModelTests` 与 `SettingsViewModelTests` 使用 fake service、fake secret store 和 fake pasteboard 覆盖成功、失败、取消、迟到响应和清空历史等路径。网络测试使用 `URLProtocol` 类 fake 验证请求构造和响应映射。

```bash
./script/test.sh
```

CI 使用 GitHub 官方 `xcode-27` runner，选择 Xcode 27.2 后执行同一测试脚本。
