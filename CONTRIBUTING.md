# 贡献指南

感谢你考虑为 MenuTranslate 做贡献。这个项目优先保证菜单栏翻译流程短、结果可信、隐私边界清晰；提交前请先确认改动符合 [README](README.md) 和 [PRD](PRD.md) 的范围。

## 开始之前

- 搜索现有 Issue，避免重复报告或重复实现。
- Bug 和安全问题分开处理。安全漏洞不要公开提交，按 [SECURITY.md](SECURITY.md) 的方式私密报告。
- 新功能先说明要解决的实际问题。OCR、划词、文档翻译、账号同步等能力目前不在项目范围内。

## 环境

- macOS 13+
- Xcode 27+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

```bash
brew install xcodegen
git clone https://github.com/SherlockGougou/MenuTranslate.git
cd MenuTranslate
./script/build_and_run.sh
```

`project.yml` 是工程配置的源文件。修改目标、Build Settings 或 Info.plist 配置后运行 `xcodegen generate`，不要手工编辑生成的 `MenuTranslate.xcodeproj`。

## 开发与测试

提交 PR 前请运行：

```bash
./script/test.sh
```

测试使用 XCTest，不访问真实 API。涉及界面或服务流程的改动可以使用仓库内的本地 mock：

```bash
python3 script/mock_openai_server.py
```

在设置中使用 `http://127.0.0.1:8765/v1`、模型 `mock-model`，API Key 留空。

新增测试应放在 `MenuTranslateTests/<TypeUnderTest>Tests.swift`，测试名使用 `testBehaviorExpectedResult`。隔离 `UserDefaults`，Keychain 使用唯一的测试 service，外部服务使用 fake 或本地 mock。

## 代码约定

- 使用四空格缩进和 Swift 5 约定；类型用 `UpperCamelCase`，成员用 `lowerCamelCase`。
- App 状态和 UI 编排保持在 `@MainActor`，通过协议注入可替换依赖。
- AppKit 互操作放在小的 representable 或 controller 中，避免扩散到 SwiftUI 页面。
- 保留现有中文界面文案，除非 PRD 明确修改。
- 注释解释代码无法表达的原因、限制和规则，不复述实现。
- 不做与当前改动无关的重排或格式化。

## 安全与隐私要求

- 不要提交真实 API Key、私钥、生产端点凭据、个人翻译内容或可识别的用户数据。
- 不要向日志、错误消息、fixture 或其他偏好设置写入原文或译文。
- 历史记录只能保存在用户可见、可清空的本地历史中；当前上限为 50 条。
- 远程端点必须使用 HTTPS；本机回环地址可使用 HTTP；重定向必须继续被拒绝。
- 新功能不得在后台读取剪贴板，不得增加未说明的遥测或远程上报。
- 修改密钥、端点、历史或剪贴板行为时，请在 PR 中单独说明安全影响。

## 提交 Pull Request

1. 一个 PR 只处理一个逻辑问题，commit subject 使用简短祈使句。
2. 在 PR 描述中写明改动范围、用户可见影响、实际执行的验证和未验证项。
3. 菜单栏、设置窗口、Liquid Glass、键盘操作或辅助功能改动请附截图或录屏。
4. CI 会在 GitHub 官方 `xcode-27` runner 上运行 `./script/test.sh`。
5. 提交贡献即表示你同意以本仓库的 [MIT License](LICENSE) 发布该贡献。

## 行为准则

参与项目即表示你同意遵守 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。
