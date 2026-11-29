import AppKit
import Carbon

/// Switches to a fixed layout (Settings.passwordLayoutID) while a password field has focus,
/// and back to the previous one afterwards, so a Czech, French or German layout doesn't turn
/// the digits of a password into ě, é or ü.
///
/// Apps turn on secure event input while a password field has focus. Checking for that is
/// cheap, so it is polled; only while it is on do we ask Accessibility whether the focused
/// element really is a password field (Terminal's Secure Keyboard Entry turns it on too).
@MainActor
public final class PasswordFieldSwitcher {
    /// While engaged, other features treat layout changes as temporary.
    public static private(set) var isEngaged = false

    private let settings: Settings
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    /// The layout to return to, set while engaged.
    private var restoreID: String?

    static let pollInterval: TimeInterval = 0.25

    public init(settings: Settings) {
        self.settings = settings
    }

    public func start() {
        observers.append(NotificationCenter.default.addObserver(forName: Settings.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applySettings() }
        })
        applySettings()
    }

    private func applySettings() {
        if settings.passwordLayoutID == nil {
            timer?.invalidate()
            timer = nil
            disengage()
        } else if timer == nil {
            let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            timer.tolerance = Self.pollInterval / 2
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    private func check() {
        guard let targetID = settings.passwordLayoutID else { return }
        guard IsSecureEventInputEnabled(), Accessibility.isTrusted else { return disengage() }
        switch TextFieldDetector.isFocusedElementSecure() {
        case true?: engage(targetID)
        case false?: disengage()
        // No answer this time: keep the current state rather than flip back and forth.
        case nil: break
        }
    }

    private func engage(_ targetID: String) {
        guard !Self.isEngaged else { return }
        let current = InputSource.current
        Self.isEngaged = true
        restoreID = current.id
        guard current.id != targetID, let target = InputSource.withID(targetID), target.isEnabled else { return }
        target.select()
    }

    private func disengage() {
        guard Self.isEngaged else { return }
        defer {
            Self.isEngaged = false
            restoreID = nil
        }
        guard let restoreID, Self.shouldRestore(current: InputSource.current.id, target: settings.passwordLayoutID, restore: restoreID),
              let source = InputSource.withID(restoreID), source.isEnabled else { return }
        source.select()
    }

    /// Restore only if the layout is still the password one: if the user picked another one
    /// meanwhile, or another feature switched for the next app, keep that.
    nonisolated static func shouldRestore(current: String, target: String?, restore: String) -> Bool {
        current == target && restore != current
    }
}
