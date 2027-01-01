import SwiftUI

/// The player's choices. Kept on the device.
struct Settings: Codable, Equatable {
    enum Appearance: String, Codable, CaseIterable, Identifiable {
        case system, light, dark
        var id: Self { self }
        var name: LocalizedStringKey {
            switch self {
            case .system: "Auto"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
        var colorScheme: ColorScheme? {
            switch self {
            case .system: nil
            case .light: .light
            case .dark: .dark
            }
        }
    }

    enum FrameRate: String, Codable, CaseIterable, Identifiable {
        case smoothest, saver
        var id: Self { self }
        var name: LocalizedStringKey { self == .smoothest ? "Smoothest" : "Save battery" }
    }

    var appearance = Appearance.system
    var sound = true
    var music = true
    var vibration = true
    var frameRate = FrameRate.smoothest
    var showsFrameRate = false
    /// How far the squad moves for each centimetre of drag.
    var dragSpeed = 1.0
    var lessMotion = false
}
