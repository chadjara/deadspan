import Foundation
import GameCore

/// Reads and writes the save and settings. Everything stays in the app's own folder on this device.
struct Storage {
    private let folder: URL

    init(folder: URL = URL.applicationSupportDirectory) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func readSave() -> Save? {
        // The older copy is used if the newest one was damaged.
        for name in ["save.json", "save-before.json"] {
            if let save: Save = read(name), save.isSound { return save }
        }
        return nil
    }

    func write(_ save: Save) {
        guard save.isSound else { return }
        let newest = folder.appending(path: "save.json"), before = folder.appending(path: "save-before.json")
        if FileManager.default.fileExists(atPath: newest.path) {
            try? FileManager.default.removeItem(at: before)
            try? FileManager.default.copyItem(at: newest, to: before)
        }
        write(save, to: "save.json")
    }

    func readSettings() -> Settings? { read("settings.json") }
    func write(_ settings: Settings) { write(settings, to: "settings.json") }

    func eraseSave() {
        for name in ["save.json", "save-before.json"] { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
    }

    private func read<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: folder.appending(path: name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write(_ value: some Encodable, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: folder.appending(path: name), options: .atomic)
    }
}
