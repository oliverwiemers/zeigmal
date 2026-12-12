import Foundation
import Observation
import ZeigmalCore

enum SettingsTab: CaseIterable { case pointer, keystrokes, look, apps }

@MainActor @Observable
final class Settings {
    private static let key = "preferences"

    var prefs: Preferences {
        didSet {
            guard prefs != oldValue else { return }
            if let data = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(data, forKey: Self.key) }
            onChange?()
        }
    }

    /// Which hot key is being recorded in the settings window.
    var recording: WritableKeyPath<Preferences, HotKey>?
    /// Hot keys another app already owns.
    var failedHotKeys: Set<WritableKeyPath<Preferences, HotKey>> = []
    var hasKeyAccess = false
    var tab = SettingsTab.pointer
    var keymapProblems: [String] = []

    @ObservationIgnored var onChange: (() -> Void)?

    init() {
        prefs = UserDefaults.standard.data(forKey: Self.key).map(Preferences.init(stored:)) ?? Preferences()
    }
}
