# Repository Guidelines

MenuTranslate is a macOS menu-bar translator built with SwiftUI and AppKit. `PRD.md` defines product behavior; `README.md` covers setup. Requirements: macOS 13+, Xcode 27+, and XcodeGen.

## Project Structure & Module Organization

- `MenuTranslate/App/`: lifecycle, menu-bar status item, and settings window.
- `MenuTranslate/Models/`, `Stores/`, and `ViewModels/`: value types, persisted settings, and `@MainActor` orchestration.
- `MenuTranslate/Services/`: networking, endpoint validation, prompts, Keychain, pasteboard, and launch-at-login.
- `MenuTranslate/Views/`: SwiftUI screens; keep AppKit interop in small representables or controllers.
- `MenuTranslate/Resources/` and `MenuTranslateTests/`: asset catalogs and XCTest suites.
- `project.yml` is the project source of truth. Use `xcodegen generate`; do not hand-edit the generated `MenuTranslate.xcodeproj`. `.build/` is ignored output.

## Build, Test, and Development Commands

- `./script/build_and_run.sh`: regenerate, build Debug, and launch.
- `./script/build_and_run.sh --verify` (or `--logs` / `--debug`): launch with process verification, log streaming, or LLDB.
- `./script/test.sh`: regenerate and run all XCTest tests in `.build/DerivedData`.
- `python3 script/mock_openai_server.py`: start a credential-free mock at `http://127.0.0.1:8765/v1`; use `mock-model` with an empty API key.

## Coding Style & Naming Conventions

Use four-space indentation and Swift 5 conventions. Types use `UpperCamelCase`, members `lowerCamelCase`, and tests `testBehaviorExpectedResult`. Keep app state on `@MainActor`, inject dependencies through protocols, and preserve the Chinese UI copy unless the PRD changes. No lint or formatter config exists; match surrounding style, avoid unrelated reformatting, and wrap long calls vertically.

## Testing Guidelines

Tests use XCTest in `MenuTranslateTests/*Tests.swift`, named after the type under test. Isolate `UserDefaults`, use unique Keychain services, and inject translation, clipboard, and secret-store fakes. Avoid live APIs and production credentials. Cover endpoint normalization, error mapping, key-origin changes, cancellation, and stale-response isolation. Coverage is collected but has no minimum threshold. Run `./script/test.sh` before handoff.

## Security & Configuration

Never put API keys in `UserDefaults`, logs, fixtures, or commits; use `SecretStoring` with Keychain. Remote endpoints must use HTTPS (loopback HTTP excepted), and redirects must remain rejected. Source or translated text may be persisted only in the user-visible, clearable translation history (maximum 50 entries); never write it to logs, fixtures, error messages, caches, or other preferences.

## Commit & Pull Request Guidelines

No commit history or PR template exists, so no prior convention is established. Use short imperative subjects and one logical change per commit, such as `Add endpoint validation tests`. PRs should state scope, user-visible effects, linked issues, and validation performed; include screenshots or recordings for menu-bar, settings, Liquid Glass, or accessibility changes. Note security impacts and checks requiring a signed build or real device.
