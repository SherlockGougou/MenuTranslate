import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private static let preferredContentSize = NSSize(width: 740, height: 548)

    private let viewModel: SettingsViewModel
    private var hasPositionedWindow = false

    init(
        viewModel: SettingsViewModel,
        settings: AppSettingsStore,
        activity: ActivityCoordinator,
        updateCheck: UpdateCheckController
    ) {
        self.viewModel = viewModel

        let rootView = SettingsView(
            viewModel: viewModel,
            settings: settings,
            activity: activity,
            updateCheck: updateCheck
        )
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.preferredContentSize),
            styleMask: [
                .titled,
                .closable,
                .miniaturizable,
                .resizable,
                .fullSizeContentView
            ],
            backing: .buffered,
            defer: false
        )
        window.title = "MenuTranslate 设置"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentViewController = hostingController
        window.setContentSize(Self.preferredContentSize)
        window.contentMinSize = NSSize(width: 700, height: 520)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.setFrameAutosaveName("MenuTranslateSettingsWindowV2")

        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard let window else {
            return
        }
        viewModel.hideAPIKey()
        viewModel.refresh()
        viewModel.refreshLaunchAtLoginState()
        NSApp.activate(ignoringOtherApps: true)

        if !hasPositionedWindow {
            hasPositionedWindow = true
            if window.frame.origin == .zero {
                window.center()
            }
        }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard viewModel.hasUnsavedChanges else {
            return true
        }
        guard confirmDiscardingChanges() else {
            return false
        }
        viewModel.discardChanges()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        viewModel.hideAPIKey()
        viewModel.cancelActiveOperations()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        viewModel.refreshLaunchAtLoginState()
    }

    func canTerminateApplication() -> Bool {
        guard viewModel.hasUnsavedChanges else {
            return true
        }
        guard confirmDiscardingChanges() else {
            return false
        }
        viewModel.discardChanges()
        return true
    }

    private func confirmDiscardingChanges() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "放弃未保存的服务配置？"
        alert.informativeText = "关闭窗口或退出应用会丢失当前未保存的 API 地址、模型或密钥更改。"
        alert.addButton(withTitle: "继续编辑")
        alert.addButton(withTitle: "放弃更改")
        return alert.runModal() == .alertSecondButtonReturn
    }
}
