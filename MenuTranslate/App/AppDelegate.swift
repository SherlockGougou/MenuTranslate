import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settingsStore: AppSettingsStore!
    private var activityCoordinator: ActivityCoordinator!
    private var translationViewModel: TranslationViewModel!
    private var settingsViewModel: SettingsViewModel!
    private var updateCheckController: UpdateCheckController!
    private var statusItemController: StatusItemController!
    private var settingsWindowController: SettingsWindowController!

    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["MENUTRANSLATE_TEST_HOST"] != "1" else {
            return
        }
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()
        configureDependencies()

        if !settingsStore.hasCompletedFirstLaunch {
            settingsStore.markFirstLaunchCompleted()
            if !settingsStore.hasUsableConfiguration {
                openSettings()
            }
        }
        updateCheckController?.checkIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let settingsWindowController,
           !settingsWindowController.canTerminateApplication() {
            return .terminateCancel
        }
        activityCoordinator?.cancelAll()
        return .terminateNow
    }

    private func configureDependencies() {
        let settingsStore = AppSettingsStore()
        let secretStore = KeychainSecretStore()
        let translationService = RemoteTranslationService()
        let activityCoordinator = ActivityCoordinator()
        let launchAtLogin = LaunchAtLoginService()
        let translationHistory = TranslationHistoryStore()
        let currentVersion = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.0.0"
        let updateCheckController = UpdateCheckController(
            service: GitHubUpdateService(appVersion: currentVersion),
            currentVersion: currentVersion
        )

        let translationViewModel = TranslationViewModel(
            settings: settingsStore,
            secretStore: secretStore,
            service: translationService,
            pasteboard: SystemPasteboardWriter(),
            history: translationHistory,
            activity: activityCoordinator
        )
        let settingsViewModel = SettingsViewModel(
            settings: settingsStore,
            secretStore: secretStore,
            service: translationService,
            activity: activityCoordinator,
            launchAtLogin: launchAtLogin
        )

        self.settingsStore = settingsStore
        self.activityCoordinator = activityCoordinator
        self.translationViewModel = translationViewModel
        self.settingsViewModel = settingsViewModel
        self.updateCheckController = updateCheckController

        settingsWindowController = SettingsWindowController(
            viewModel: settingsViewModel,
            settings: settingsStore,
            activity: activityCoordinator,
            updateCheck: updateCheckController
        )
        statusItemController = StatusItemController(
            translationViewModel: translationViewModel,
            settings: settingsStore,
            history: translationHistory,
            activity: activityCoordinator
        ) { [weak self] in
            self?.openSettings()
        }
    }

    private func openSettings() {
        statusItemController?.closePopover()
        settingsWindowController?.show()
    }

    @objc
    private func openSettingsFromMenu() {
        openSettings()
    }

    @objc
    private func openTranslationPanelFromMenu() {
        statusItemController?.showPopover()
    }

    @objc
    private func quitFromMenu() {
        NSApp.terminate(nil)
    }

    @objc
    private func openRepository() {
        NSWorkspace.shared.open(AppLinks.repositoryURL)
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "MenuTranslate")
        let panelItem = NSMenuItem(
            title: "打开翻译面板",
            action: #selector(openTranslationPanelFromMenu),
            keyEquivalent: "t"
        )
        panelItem.keyEquivalentModifierMask = [.command, .shift]
        panelItem.target = self
        appMenu.addItem(panelItem)
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(openSettingsFromMenu),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        let repositoryItem = NSMenuItem(
            title: "GitHub 仓库",
            action: #selector(openRepository),
            keyEquivalent: ""
        )
        repositoryItem.target = self
        appMenu.addItem(repositoryItem)
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "退出 MenuTranslate",
            action: #selector(quitFromMenu),
            keyEquivalent: "q"
        )
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(
            withTitle: "撤销",
            action: Selector(("undo:")),
            keyEquivalent: "z"
        )
        editMenu.addItem(
            withTitle: "重做",
            action: Selector(("redo:")),
            keyEquivalent: "Z"
        )
        editMenu.addItem(.separator())
        editMenu.addItem(
            withTitle: "剪切",
            action: #selector(NSText.cut(_:)),
            keyEquivalent: "x"
        )
        editMenu.addItem(
            withTitle: "复制",
            action: #selector(NSText.copy(_:)),
            keyEquivalent: "c"
        )
        editMenu.addItem(
            withTitle: "粘贴",
            action: #selector(NSText.paste(_:)),
            keyEquivalent: "v"
        )
        editMenu.addItem(
            withTitle: "全选",
            action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a"
        )
        editMenuItem.submenu = editMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "窗口")
        let closeItem = NSMenuItem(
            title: "关闭窗口",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        windowMenu.addItem(closeItem)
        windowMenuItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}

