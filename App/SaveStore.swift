import Foundation

/// Keeps the save on the device and, if the player uses iCloud, on their other devices too.
@MainActor
final class SaveStore {
    /// Called when another device has moved the save forward.
    var onCloudChange: ((String) -> Void)?

    private let key = "save"
    private let local = UserDefaults.standard
    private let cloud = NSUbiquitousKeyValueStore.default

    init() {
        #if DEBUG
        // UI tests start the app part-way through the game.
        if let json = ProcessInfo.processInfo.environment["DEADSPAN_SAVE"] { local.set(json, forKey: key) }
        #endif
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cloudChanged() }
        }
        cloud.synchronize()
    }

    /// The save that is furthest along, from this device or iCloud.
    func read() -> String? {
        let here = local.string(forKey: key), there = cloud.string(forKey: key)
        return Self.isAhead(there, of: here) ? there : here
    }

    func write(_ json: String) {
        // The game's save is under 1 KB. Ignore anything that is not one.
        guard json.utf8.count < 20_000, Rank(json) != nil else { return }
        local.set(json, forKey: key)
        if !Self.isAhead(cloud.string(forKey: key), of: json) { cloud.set(json, forKey: key) }
    }

    private func cloudChanged() {
        guard let there = cloud.string(forKey: key), Self.isAhead(there, of: local.string(forKey: key)) else { return }
        onCloudChange?(there)
    }

    private static func isAhead(_ first: String?, of second: String?) -> Bool {
        guard let first = Rank(first) else { return false }
        guard let second = Rank(second) else { return true }
        return first > second
    }
}

/// How far along a save is: restarts first, then level, then time. The game compares saves the same way.
private struct Rank: Comparable, Decodable {
    var restarts: Int?
    var level: Int
    var time: Double?

    enum CodingKeys: String, CodingKey { case restarts = "r", level = "lv", time = "t" }

    init?(_ json: String?) {
        guard let data = json?.data(using: .utf8),
              let rank = try? JSONDecoder().decode(Rank.self, from: data), rank.level >= 1 else { return nil }
        self = rank
    }

    static func < (a: Rank, b: Rank) -> Bool {
        (a.restarts ?? 0, a.level, a.time ?? 0) < (b.restarts ?? 0, b.level, b.time ?? 0)
    }
}
