import AppKit
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let translationViewModel: TranslationViewModel
    private let settings: AppSettingsStore
    private let history: TranslationHistoryStore
    private let activity: ActivityCoordinator
    private let onOpenSettings: () -> Void

    init(
        translationViewModel: TranslationViewModel,
        settings: AppSettingsStore,
        history: TranslationHistoryStore,
        activity: ActivityCoordinator,
        onOpenSettings: @escaping () -> Void
    ) {
        self.translationViewModel = translationViewModel
        self.settings = settings
        self.history = history
        self.activity = activity
        self.onOpenSettings = onOpenSettings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        configureStatusItem()
        configurePopover()
    }

    func closePopover() {
        guard popover.isShown else {
            return
        }
        popover.performClose(nil)
    }

    func showPopover() {
        guard !popover.isShown else {
            popover.contentViewController?.view.window?.makeKey()
            return
        }
        togglePopover()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else {
            return
        }

        guard let image = NSImage(named: "MenuBarIcon") else {
            assertionFailure("MenuBarIcon asset is unavailable")
            return
        }
        image.isTemplate = true
        image.size = NSSize(width: 18, height: 18)
        button.image = image
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "MenuTranslate 翻译"
        button.setAccessibilityLabel("MenuTranslate 翻译")
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 420, height: 238)

        let rootView = TranslationPanelView(
            viewModel: translationViewModel,
            settings: settings,
            history: history,
            activity: activity,
            onOpenSettings: { [weak self] in
                self?.closePopover()
                self?.onOpenSettings()
            },
            onClose: { [weak self] in
                self?.closePopover()
            },
            onPreferredHeightChange: { [weak self] height in
                self?.popover.contentSize = NSSize(width: 420, height: height)
            }
        )
        popover.contentViewController = NSHostingController(rootView: rootView)
    }

    @objc
    private func statusItemClicked() {
        guard let event = NSApp.currentEvent else {
            return
        }
        if event.type == .rightMouseUp {
            showContextMenu(with: event)
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem.button else {
            return
        }

        if popover.isShown {
            popover.performClose(nil)
            return
        }

        translationViewModel.panelWillShow()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showContextMenu(with event: NSEvent) {
        guard let button = statusItem.button else {
            return
        }
        closePopover()

        let menu = NSMenu()
        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(openSettingsFromContextMenu),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        let repositoryItem = NSMenuItem(
            title: "GitHub 仓库",
            action: #selector(openRepository),
            keyEquivalent: ""
        )
        repositoryItem.target = self
        menu.addItem(repositoryItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 MenuTranslate",
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        NSMenu.popUpContextMenu(menu, with: event, for: button)
    }

    @objc
    private func openSettingsFromContextMenu() {
        onOpenSettings()
    }

    @objc
    private func quitApplication() {
        NSApp.terminate(nil)
    }

    @objc
    private func openRepository() {
        NSWorkspace.shared.open(AppLinks.repositoryURL)
    }

    func popoverWillShow(_ notification: Notification) {
        statusItem.button?.highlight(true)
    }

    func popoverDidShow(_ notification: Notification) {
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        translationViewModel.panelWillClose()
    }
}

