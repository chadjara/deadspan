import UIKit

/// Vibration. iOS plays nothing if the player has turned haptics off for the whole phone.
@MainActor final class Haptics {
    var isOn = true
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let tap = UISelectionFeedbackGenerator()
    private let notice = UINotificationFeedbackGenerator()
    private var lastKnock = 0.0

    func select() { if isOn { tap.selectionChanged() } }
    func good() { if isOn { light.impactOccurred(intensity: 0.7) } }
    func result(won: Bool) { if isOn { notice.notificationOccurred(won ? .success : .error) } }

    /// Explosions come in bursts, so only a few each second are felt.
    func knock(_ strength: Float, at time: Double) {
        guard isOn, strength > 0.45, time - lastKnock > 0.18 else { return }
        lastKnock = time
        heavy.impactOccurred(intensity: CGFloat(min(1, strength)))
    }
}
