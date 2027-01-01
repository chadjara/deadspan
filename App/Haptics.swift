import UIKit

/// Turns the game's events into vibration. iOS plays nothing if the player has turned haptics off.
@MainActor
final class Haptics {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let tap = UISelectionFeedbackGenerator()
    private let notice = UINotificationFeedbackGenerator()

    func play(_ kind: String) {
        switch kind {
        case "light": light.impactOccurred(intensity: 0.7)
        case "medium": medium.impactOccurred()
        case "heavy": heavy.impactOccurred()
        case "tap": tap.selectionChanged()
        case "success": notice.notificationOccurred(.success)
        case "error": notice.notificationOccurred(.error)
        default: break
        }
    }
}
