//
//  AppDelegate.swift
//  SpaceEyePlus
//
//  Created by Michael Galliers on 8/7/22.
//

import Cocoa
import os
import SwiftUI

@main
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    /// How long to wait after the displays change before updating the wallpaper, as changes
    /// tend to come several at a time (in seconds)
    private static let displayChangeDelay: TimeInterval = 0.2

    private let log = Logger.app("app")

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var model: AppModel!
    private var feedback: FeedbackController!

    private var heartbeat: Timer?
    private var displayUpdate: Task<Void, Never>?
    private var isScreenLocked = false
    private var appearanceObservation: NSKeyValueObservation?

    // MARK: Starting and stopping

    func applicationDidFinishLaunching(_ notification: Notification) {
        log.info("Starting SpaceEye \(AppConstants.appVersion, privacy: .public)")
        NSApp.mainMenu = makeMainMenu()

        let model = AppModel()
        self.model = model
        feedback = FeedbackController(isWindowOpen: { [weak self] in
            self?.popover.isShown ?? false
        })
        setUpStatusItem()
        setUpPopover()
        followTheme()

        LoginItem.setEnabled(AppConfigStore.startOnLogin)
        observeSystem()
        startHeartbeat()

        if AppConfigStore.firstRun {
            beginOnboarding()
        }
        Task {
            await model.start()
        }
        // Update the wallpaper, choosing a view for a new user first
        Task {
            await DefaultViewChooser.ensureDefaultView()
            await WallpaperManager.shared.update(initiator: .user)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        heartbeat?.invalidate()
        displayUpdate?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    /// Called when the app is opened while it is already running.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return false
    }

    /// Make the menus of the app. They are only seen while a new user is shown around, but
    /// their shortcuts always work while the window is open.
    private func makeMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: L("Quit SpaceEye"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
        )
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editMenu = NSMenu(title: L("Edit"))
        editMenu.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem()
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        return mainMenu
    }

    // MARK: Window

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            // A template image, which macOS colors to suit the menu bar
            let image = NSImage(named: "MenuBarIcon")
            image?.isTemplate = true
            image?.accessibilityDescription = "SpaceEye"
            button.image = image
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
    }

    private func setUpPopover() {
        let popover = NSPopover()
        popover.contentSize = NSSize(width: WINDOW_WIDTH, height: WINDOW_HEIGHT)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: RootView(model: model))
        popover.delegate = self
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    /// Open the window under the app's icon in the menu bar.
    private func showPopover() {
        guard let button = statusItem.button, !popover.isShown else {
            return
        }
        // On a small screen, the window is no taller than there is room for
        let screen = button.window?.screen ?? NSScreen.main
        let height = getWindowHeight(workAreaHeight: screen.map { Double($0.visibleFrame.height) } ?? WINDOW_HEIGHT)
        model.windowHeight = height
        popover.contentSize = NSSize(width: WINDOW_WIDTH, height: height)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        updateWindowAppearance()
        NSApp.activate(ignoringOtherApps: true)
        if let window = popover.contentViewController?.view.window {
            window.makeKey()
            // Nothing is picked out for the keyboard until the user reaches for it
            window.makeFirstResponder(nil)
        }
    }

    // MARK: Theme

    /// Give the app the theme the user chose, now and whenever they choose another.
    private func followTheme() {
        model.onThemeChange = { [weak self] theme in
            self?.applyTheme(theme)
        }
        applyTheme(model.theme)
        // While the app follows the system, it changes when the system does
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.updateWindowAppearance()
            }
        }
    }

    /// Make the app light, dark, or as the system is.
    private func applyTheme(_ theme: ThemeChoice) {
        log.info("Theme: \(theme.rawValue, privacy: .public)")
        switch theme {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        updateWindowAppearance()
    }

    /// Give the window the appearance of the app.
    ///
    /// Left to itself, the window takes after the menu bar it hangs from, which is light or
    /// dark to suit the wallpaper rather than as the app or the system is set.
    private func updateWindowAppearance() {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        if popover.appearance?.name != appearance?.name {
            popover.appearance = appearance
        }
        // While the window is open, what it is drawn on only changes with the window itself
        if let window = popover.contentViewController?.view.window, window.appearance?.name != appearance?.name {
            window.appearance = appearance
        }
    }

    func popoverDidShow(_ notification: Notification) {
        log.debug("Window opened")
        model.windowDidShow()
        feedback.handleWindowShown()
    }

    func popoverDidClose(_ notification: Notification) {
        log.debug("Window closed")
        model.windowDidHide()
    }

    // MARK: Onboarding

    /// Show a new user around: open the window for them, and keep it open until they are done.
    private func beginOnboarding() {
        // The app has an icon in the Dock until then, so it can be found if the window is lost
        NSApp.setActivationPolicy(.regular)
        // The window stays open when the user clicks somewhere else
        popover.behavior = .applicationDefined
        model.onFinishOnboarding = { [weak self] in
            self?.endOnboarding()
        }
        // Once the app's icon has taken its place in the menu bar
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.showPopover()
        }
    }

    /// Go back to being an app that lives in the menu bar only.
    private func endOnboarding() {
        model.onFinishOnboarding = nil
        NSApp.setActivationPolicy(.accessory)
        // Losing the Dock icon takes the focus away from the app, which would close the window
        // if it were closing on its own already
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else {
                return
            }
            if self.popover.isShown {
                NSApp.activate(ignoringOtherApps: true)
                self.popover.contentViewController?.view.window?.makeKey()
            }
            self.popover.behavior = .transient
        }
    }

    // MARK: Keeping the wallpaper up to date

    /// Check whether there is anything to do, at a regular interval.
    private func startHeartbeat() {
        let timer = Timer(timeInterval: AppConstants.heartbeatInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.runHeartbeat()
            }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
    }

    private func runHeartbeat() async {
        // Nobody is looking at the desktop while the screen is locked
        guard !isScreenLocked else {
            log.debug("Not updating from heartbeat because screen locked")
            return
        }
        // A new user may not have a view yet, if one couldn't be chosen for them at startup
        await DefaultViewChooser.ensureDefaultView()
        await WallpaperManager.shared.update(initiator: .heartbeat)
    }

    /// Watch for the things that mean the wallpaper may need to be set again.
    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(activeSpaceDidChange), name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        workspace.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil
        )
        workspace.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.screensDidWakeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysDidChange), name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(
            self, selector: #selector(screenDidLock), name: Notification.Name("com.apple.screenIsLocked"), object: nil
        )
        distributed.addObserver(
            self, selector: #selector(screenDidUnlock), name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )
    }

    /// Update the wallpaper because something about the displays changed, once the changes
    /// have stopped coming.
    private func updateForDisplayChange() {
        displayUpdate?.cancel()
        displayUpdate = Task {
            try? await Task.sleep(nanoseconds: UInt64(Self.displayChangeDelay * 1_000_000_000))
            guard !Task.isCancelled else {
                return
            }
            await WallpaperManager.shared.update(initiator: .displayChangeWatcher)
        }
    }

    @objc private func activeSpaceDidChange() {
        log.debug("Active space changed")
        // A request to show SpaceEye on the desktop the user was on isn't meant for this one
        WallpaperManager.shared.cancelDesktopRequests()
        // Done right away, as the user is looking at the desktop they moved to
        displayUpdate?.cancel()
        Task {
            await WallpaperManager.shared.update(initiator: .displayChangeWatcher)
        }
    }

    @objc private func displaysDidChange() {
        log.debug("Displays changed")
        model.refreshDisplayTargets()
        updateForDisplayChange()
    }

    @objc private func systemDidWake() {
        log.debug("System resumed")
        updateForDisplayChange()
    }

    @objc private func screenDidLock() {
        isScreenLocked = true
    }

    @objc private func screenDidUnlock() {
        log.debug("Screen unlocked")
        isScreenLocked = false
        updateForDisplayChange()
    }
}
