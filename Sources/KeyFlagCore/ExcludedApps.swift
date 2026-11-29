import AppKit
import UniformTypeIdentifiers

/// Apps where the indicators stay hidden (Settings.excludedApps), and the menu that edits them.
///
/// Terminals are the usual case: their whole window is one text area, so the flag next to
/// the pointer would follow it everywhere.
@MainActor
enum ExcludedApps {
    /// Terminal emulators offered by "Add Terminals".
    nonisolated static let terminalBundleIDs = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty",
        "org.alacritty",
        "com.github.wez.wezterm",
        "co.zeit.hyper",
        "com.raphaelamorim.rio",
        "org.tabby",
    ]

    /// `excluded` with `additions` appended, keeping the order and skipping duplicates.
    nonisolated static func adding(_ additions: [String], to excluded: [String]) -> [String] {
        var result = excluded
        for id in additions where !result.contains(id) {
            result.append(id)
        }
        return result
    }

    static func installedTerminals() -> [String] {
        terminalBundleIDs.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
    }

    static func displayName(bundleID: String) -> String {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
           let name = app.localizedName {
            return name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return bundleID
    }

    static func icon(bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }
}

/// Indicator ▸ Hide in Apps.
@MainActor
final class ExcludedAppsMenu: NSObject {
    private let settings: Settings

    init(settings: Settings) {
        self.settings = settings
    }

    func makeItem() -> NSMenuItem {
        let menu = NSMenu()
        let excluded = settings.excludedApps

        // Our menu doesn't activate KeyFlag, so the frontmost app is the one the user was in.
        if let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier,
           id != Bundle.main.bundleIdentifier {
            let item = NSMenuItem(title: "Hide in \(front.localizedName ?? id)", action: #selector(toggleApp(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = excluded.contains(id) ? .on : .off
            item.image = ExcludedApps.icon(bundleID: id)
            menu.addItem(item)
            menu.addItem(.separator())
        }

        if !excluded.isEmpty {
            let header = NSMenuItem(title: "Hidden In", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for id in excluded.sorted(by: { ExcludedApps.displayName(bundleID: $0).localizedStandardCompare(ExcludedApps.displayName(bundleID: $1)) == .orderedAscending }) {
                let item = NSMenuItem(title: ExcludedApps.displayName(bundleID: id), action: #selector(toggleApp(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = id
                item.state = .on
                item.image = ExcludedApps.icon(bundleID: id)
                item.indentationLevel = 1
                item.toolTip = "Choose to show the indicator in this app again."
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        let terminals = ExcludedApps.installedTerminals().filter { !excluded.contains($0) }
        if !terminals.isEmpty {
            let item = NSMenuItem(title: "Add Terminals", action: #selector(addTerminals), keyEquivalent: "")
            item.target = self
            item.toolTip = "Hides the indicator in " + terminals.map(ExcludedApps.displayName(bundleID:)).formatted(.list(type: .and)) + "."
            menu.addItem(item)
        }
        let choose = NSMenuItem(title: "Add App…", action: #selector(chooseApp), keyEquivalent: "")
        choose.target = self
        menu.addItem(choose)

        let parent = NSMenuItem(title: "Hide in Apps", action: nil, keyEquivalent: "")
        parent.submenu = menu
        parent.image = NSImage(systemSymbolName: "app.badge.checkmark", accessibilityDescription: nil)
        parent.toolTip = "Apps where neither the pointer nor the caret indicator shows, such as terminals, whose whole window is one text area."
        return parent
    }

    @objc private func toggleApp(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if settings.excludedApps.contains(id) {
            settings.excludedApps.removeAll { $0 == id }
        } else {
            settings.excludedApps = ExcludedApps.adding([id], to: settings.excludedApps)
        }
    }

    @objc private func addTerminals() {
        settings.excludedApps = ExcludedApps.adding(ExcludedApps.installedTerminals(), to: settings.excludedApps)
    }

    @objc private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "Hide the Indicator in Apps"
        panel.prompt = "Hide"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        settings.excludedApps = ExcludedApps.adding(ids, to: settings.excludedApps)
    }
}
