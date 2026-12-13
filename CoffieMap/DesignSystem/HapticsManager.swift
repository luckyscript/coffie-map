import CoreHaptics
import UIKit

/// Unified haptics controller supporting Taptic UI feedback & CoreHaptics bean-clink physics collisions.
@MainActor
final class HapticsManager {
    static let shared = HapticsManager()

    private var engine: CHHapticEngine?
    private var lastCollisionHapticTime: TimeInterval = 0
    private let collisionCooldown: TimeInterval = 0.065

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private let selectionGen = UISelectionFeedbackGenerator()
    private let notificationGen = UINotificationFeedbackGenerator()

    private init() {
        prepareEngine()
    }

    private func prepareEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let hapticEngine = try CHHapticEngine()
            hapticEngine.playsHapticsOnly = true
            hapticEngine.stoppedHandler = { _ in }
            hapticEngine.resetHandler = { [weak self] in
                Task { @MainActor in
                    try? self?.engine?.start()
                }
            }
            try hapticEngine.start()
            self.engine = hapticEngine
        } catch {
            self.engine = nil
        }
    }

    func selection() {
        selectionGen.selectionChanged()
    }

    func lightTap() {
        lightImpact.impactOccurred()
    }

    func mediumTap() {
        mediumImpact.impactOccurred()
    }

    func softTap() {
        softImpact.impactOccurred()
    }

    func success() {
        notificationGen.notificationOccurred(.success)
    }

    func warning() {
        notificationGen.notificationOccurred(.warning)
    }

    /// Plays a crisp, glass-clink transient haptic scaled to SpriteKit collision impulse.
    func beanCollision(impulse: CGFloat) {
        let now = CACurrentMediaTime()
        guard now - lastCollisionHapticTime >= collisionCooldown else { return }
        lastCollisionHapticTime = now

        let normalized = min(max(Float(impulse / 18.0), 0.18), 0.85)
        guard let engine, CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(normalized))
            return
        }

        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: normalized)
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.72)
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [intensity, sharpness],
            relativeTime: 0
        )

        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {
            lightImpact.impactOccurred(intensity: CGFloat(normalized))
        }
    }
}
