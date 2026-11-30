import SwiftUI

/// Syncs Pick'em picks, pinned fantasy players, favourite teams and the fantasy scoring preset between Macs
/// using iCloud key-value storage.
///
/// - Off by default (Settings toggle "icloud_sync_enabled").
/// - Does nothing until the iCloud "Key-value storage" capability is added to the target (see the README),
///   so shipping this code without the capability is harmless.
/// - Last writer wins: the most recently changed Mac replaces the other's picks and pins. Deleting a pick or
///   unpinning a player therefore syncs correctly, but two Macs edited at the same moment will not be merged.
@MainActor
enum CloudSync {
    private static let picksKey = "hockeynow.picks"
    private static let pinnedKey = "hockeynow.pinned"
    private static let settingsKey = "hockeynow.settings"
    private static let modifiedKey = "hockeynow.modified"
    private static let localModifiedKey = "icloud_local_modified"
    private static let syncedSettings = ["favorite_team_abbreviation", "extra_favorite_teams", FantasyPreset.storageKey]
    private static var started = false
    private static var applyingRemote = false
    /// The synced settings as last seen on this Mac, so only a real local change is pushed.
    private static var lastSettingsSnapshot: [String: String] = currentSettings()

    private static func currentSettings() -> [String: String] {
        let defaults = UserDefaults.standard
        return Dictionary(uniqueKeysWithValues: syncedSettings.compactMap { key in defaults.string(forKey: key).map { (key, $0) } })
    }

    static var isEnabled: Bool { hockeyNowBool("icloud_sync_enabled", default: false) }

    static func start() {
        guard !started else { return }
        started = true
        let store = NSUbiquitousKeyValueStore.default
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { pull() }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { settingsMayHaveChanged() }
        }
        store.synchronize()
        pull()
    }

    /// Called by `PicksFantasyStore` after it saves locally.
    static func push(picks: Data?, pinned: Data?) {
        guard isEnabled, !applyingRemote else { return }
        let store = NSUbiquitousKeyValueStore.default
        if let picks { store.set(picks, forKey: picksKey) }
        if let pinned { store.set(pinned, forKey: pinnedKey) }
        stampAndPushSettings(store)
    }

    private static func settingsMayHaveChanged() {
        guard isEnabled, !applyingRemote, currentSettings() != lastSettingsSnapshot else { return }
        stampAndPushSettings(NSUbiquitousKeyValueStore.default)
    }

    private static func stampAndPushSettings(_ store: NSUbiquitousKeyValueStore) {
        let defaults = UserDefaults.standard
        let settings = currentSettings()
        lastSettingsSnapshot = settings
        store.set(settings, forKey: settingsKey)
        let now = Date().timeIntervalSince1970
        store.set(now, forKey: modifiedKey)
        defaults.set(now, forKey: localModifiedKey)
        store.synchronize()
    }

    static func pull() {
        guard isEnabled else { return }
        let store = NSUbiquitousKeyValueStore.default
        let remoteModified = store.double(forKey: modifiedKey)
        let defaults = UserDefaults.standard
        if remoteModified == 0 { PicksFantasyStore.shared.pushToCloud(); return }   // nothing in iCloud yet: upload this Mac's copy
        guard remoteModified > defaults.double(forKey: localModifiedKey) else { return }
        applyingRemote = true
        defer { applyingRemote = false }
        let picks = store.data(forKey: picksKey).flatMap { try? JSONDecoder().decode([String: GamePick].self, from: $0) }
        let pinned = store.data(forKey: pinnedKey).flatMap { try? JSONDecoder().decode([PinnedPlayer].self, from: $0) }
        PicksFantasyStore.shared.replaceFromCloud(picks: picks, pinned: pinned)
        if let settings = store.dictionary(forKey: settingsKey) as? [String: String] {
            for key in syncedSettings { if let value = settings[key], defaults.string(forKey: key) != value { defaults.set(value, forKey: key) } }
        }
        defaults.set(remoteModified, forKey: localModifiedKey)
        lastSettingsSnapshot = currentSettings()
    }
}

struct CloudSyncSettingsRow: View {
    @AppStorage("icloud_sync_enabled") private var enabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            SettingsRow(label: "Sync picks & pins with iCloud") {
                Toggle("", isOn: $enabled).toggleStyle(.switch).labelsHidden()
                    .onChange(of: enabled) { _, isOn in if isOn { CloudSync.pull() } }
            }
            Text("Pick'em picks, pinned players, favourite teams and the fantasy preset follow you between Macs. The most recent change wins.")
                .font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
        }
    }
}
