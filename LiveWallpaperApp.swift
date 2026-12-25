/*
 * This file is part of LiveWallpaper – LiveWallpaper App for macOS.
 * Copyright (C) 2025 Bios thusvill
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import SwiftUI
import AppKit
import Combine
import ApplicationServices
import ServiceManagement

let sharedEngine = WallpaperEngine.shared()

@main
struct LiveWallpaperApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }

}


@MainActor
final class WallpaperWindowState: ObservableObject {
    @Published var showingSettings = false
    @Published var showMenuBarIcon = UserDefaults.standard.object(
        forKey: UserDefaultsKeys.showMenuBarIcon) as? Bool ?? true {
        didSet { UserDefaults.standard.set(showMenuBarIcon, forKey: UserDefaultsKeys.showMenuBarIcon) }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var menuBarObservation: AnyCancellable?
    var window: NSWindow?
    private let windowState = WallpaperWindowState()

    let engine = sharedEngine

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        menuBarObservation = windowState.$showMenuBarIcon
            .removeDuplicates()
            .sink { [weak self] visible in self?.setMenuBarIcon(visible) }

        if !hasAccessibilityAccess() {
            requestAccessibilityAccess()
        }
        if !isLoginItemEnabled() {
            setLoginItem(enabled: true)
        }

        // A manual launch must provide a way in even with no status item.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let launchReason = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        let backgroundLaunch = [keyAELaunchedAsLogInItem, keyAELaunchedAsServiceItem].contains {
            event?.paramDescriptor(forKeyword: $0) != nil || launchReason == $0
        }
        if !windowState.showMenuBarIcon && !backgroundLaunch &&
            !CommandLine.arguments.contains("--background") {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func setMenuBarIcon(_ visible: Bool) {
        if !visible {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "play.desktopcomputer",
                                     accessibilityDescription: "LiveWallpaper")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: NSLocalizedString("Show window", comment: ""), action: #selector(showWindow), keyEquivalent: "s"))
        menu.addItem(NSMenuItem(title: NSLocalizedString("Hide window", comment: ""), action: #selector(hideWindow), keyEquivalent: "h"))
        let refreshItem = NSMenuItem(title: NSLocalizedString("Refresh", comment: ""),
                                     action: #selector(refreshWallpapers),
                                     keyEquivalent: "")
        refreshItem.target = self
        menu.addItem(refreshItem)
        menu.addItem(NSMenuItem(title: NSLocalizedString("Settings", comment: "") + "…",
                                action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: NSLocalizedString("Quit", comment: ""), action: #selector(quit), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    private func makeWindow() -> NSWindow {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        w.collectionBehavior.insert(.moveToActiveSpace)
        w.toolbarStyle = .unifiedCompact
        w.contentMinSize = NSSize(width: 600, height: 440)
        w.center()
        w.contentView = NSHostingView(rootView: ContentView(windowState: windowState))
        w.title = "LiveWallpaper"
        w.isReleasedWhenClosed = false
        w.delegate = self
        return w
    }

    @objc func showWindow() {
        if window == nil { window = makeWindow() }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.attachedSheet?.makeKeyAndOrderFront(nil)
    }

    @objc func showSettings() {
        showWindow()
        windowState.showingSettings = true
    }

    @objc func hideWindow() {
        window?.close()
    }

    @objc func refreshWallpapers() {
        engine?.refreshWallpapers()
    }

    func windowWillClose(_ notification: Notification) {
        windowState.showingSettings = false
        window?.contentView = nil
        window = nil
        ThumbnailCache.shared.clearCache()
        ThumbnailCache.shared.tearDownObservers()
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine?.terminateApplication()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }
}

// MARK: Permission Access

func hasAccessibilityAccess() -> Bool {
    return AXIsProcessTrusted()
}

func requestAccessibilityAccess() {
    let options: [String: Bool] = ["AXTrustedCheckOptionPrompt": true]
    AXIsProcessTrustedWithOptions(options as CFDictionary)
}

func isLoginItemEnabled() -> Bool {
    return UserDefaults.standard.bool(forKey: UserDefaultsKeys.launchAtLogin)
}


func setLoginItem(enabled: Bool) {
    guard let bundleId = Bundle.main.bundleIdentifier else { return }

    if SMLoginItemSetEnabled(bundleId as CFString, enabled) {
        UserDefaults.standard.set(enabled, forKey: UserDefaultsKeys.launchAtLogin)
    } else {
        print("❌ Failed to update login items")
    }
}
