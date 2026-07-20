import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let model = AppModel()

    private let popover = NSPopover()
    private let hotkeyManager = HotkeyManager()
    private var statusItem: NSStatusItem?
    private var localEventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var vaultStateObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "EnClip")
            button.toolTip = "EnClip"
            button.target = self
            button.action = #selector(togglePopover)
        }
        self.statusItem = statusItem

        popover.behavior = .applicationDefined
        popover.animates = true
        popover.contentSize = NSSize(width: 430, height: 520)
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: MenuBarRootView().environmentObject(model)
        )
        model.onRequestPopoverClose = { [weak self] in
            self?.popover.performClose(nil)
        }
        installDismissalMonitors()
        vaultStateObserver = model.$vaultState.sink { [weak self] state in
            guard let self else { return }
            guard state == .unlocked, self.popover.isShown else { return }
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                self.popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
            }
        }

        let hotkeyAction: () -> Void = { [weak self] in
            self?.showPopover()
        }
        model.onRequestHotkeyChange = { [weak self] configuration in
            guard let self else { return }
            try self.hotkeyManager.register(configuration, action: hotkeyAction)
        }
        do {
            try hotkeyManager.register(model.globalHotkey, action: hotkeyAction)
        } catch {
            model.reportError("Global hotkey unavailable: \(error.localizedDescription)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.lock()
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
        if let resignActiveObserver { NotificationCenter.default.removeObserver(resignActiveObserver) }
    }

    func popoverDidClose(_ notification: Notification) {
        model.menuClosed()
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button else { return }
        if !popover.isShown {
            model.prepareForPopover(targetApplication: NSWorkspace.shared.frontmostApplication)
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            DispatchQueue.main.async { [weak self] in
                self?.popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
            }
        }
        model.menuOpened()
    }

    private func installDismissalMonitors() {
        localEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { [weak self] event in
            guard let self, self.popover.isShown else { return event }
            if event.type == .keyDown, event.keyCode == 53 {
                self.popover.performClose(nil)
                return nil
            }
            guard event.type == .leftMouseDown || event.type == .rightMouseDown else {
                return event
            }
            let popoverWindow = self.popover.contentViewController?.view.window
            let statusWindow = self.statusItem?.button?.window
            if event.window !== popoverWindow,
               event.window !== statusWindow,
               self.model.vaultState != .unlocking {
                self.popover.performClose(nil)
            }
            return event
        }

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self,
                      self.popover.isShown,
                      self.model.vaultState != .unlocking
                else { return }
                self.popover.performClose(nil)
            }
        }
    }

}
