import CoreMotion
import SpriteKit
import UIKit

struct BeanJarItem: Equatable, Identifiable, Sendable {
    let id: UUID
    let skin: BeanSkin
    let label: String
}

/// FocusPomo-inspired 2D rigid-body physics scene rendering falling, tumbling, tappable coffee beans inside a glass jar.
final class BeanJarScene: SKScene, @preconcurrency SKPhysicsContactDelegate {
    private let motionManager = CMMotionManager()
    private var renderedItemIDs: [UUID] = []
    private var textureCache: [BeanSkin: SKTexture] = [:]

    var onSelectBean: ((UUID) -> Void)?

    private let beanCategory: UInt32 = 0x1 << 0
    private let wallCategory: UInt32 = 0x1 << 1
    private let maxActivePhysicsBeans = 80

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        scaleMode = .resizeFill
        physicsWorld.gravity = CGVector(dx: 0, dy: -9.6)
        physicsWorld.contactDelegate = self
        rebuildJarBoundaries()
        startMotionUpdates()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        rebuildJarBoundaries()
    }

    override func willMove(from view: SKView) {
        super.willMove(from: view)
        stopMotionUpdates()
    }

    func setMotionActive(_ active: Bool) {
        if active {
            isPaused = false
            startMotionUpdates()
        } else {
            stopMotionUpdates()
            isPaused = true
        }
    }

    private func rebuildJarBoundaries() {
        guard size.width > 20, size.height > 20 else { return }
        let insetRect = CGRect(
            x: 12,
            y: 10,
            width: max(40, size.width - 24),
            height: max(40, size.height - 16)
        )
        let path = CGPath(roundedRect: insetRect, cornerWidth: 28, cornerHeight: 28, transform: nil)
        let body = SKPhysicsBody(edgeLoopFrom: path)
        body.friction = 0.42
        body.restitution = 0.25
        body.categoryBitMask = wallCategory
        body.contactTestBitMask = beanCategory
        physicsBody = body
    }

    /// Synchronizes current month's check-in beans; animates newly added beans dropping from top!
    func syncBeans(_ items: [BeanJarItem]) {
        let capped = Array(items.prefix(maxActivePhysicsBeans))
        let newIDs = capped.map(\.id)
        if newIDs == renderedItemIDs { return }

        let oldSet = Set(renderedItemIDs)
        let newSet = Set(newIDs)

        // If month changed or beans were removed, rebuild cleanly with staggered cascade drop
        if !oldSet.isSubset(of: newSet) || renderedItemIDs.isEmpty {
            removeAllChildren()
            renderedItemIDs = newIDs
            for (index, item) in capped.enumerated() {
                let delay = Double(index) * 0.055
                run(.sequence([
                    .wait(forDuration: delay),
                    .run { [weak self] in
                        self?.spawnBeanNode(item: item, fromTop: true)
                    }
                ]))
            }
            return
        }

        // Incremental drop for newly saved check-in!
        let addedItems = capped.filter { !oldSet.contains($0.id) }
        renderedItemIDs = newIDs
        for (idx, item) in addedItems.enumerated() {
            run(.sequence([
                .wait(forDuration: Double(idx) * 0.1),
                .run { [weak self] in
                    self?.spawnBeanNode(item: item, fromTop: true)
                }
            ]))
        }
    }

    /// Applies an organic playful shake impulse (great for both real devices and Simulator play!).
    func applyShakeImpulse() {
        for node in children {
            guard let body = node.physicsBody else { continue }
            let dx = CGFloat.random(in: -22...22)
            let dy = CGFloat.random(in: 14...32)
            body.applyImpulse(CGVector(dx: dx, dy: dy))
            body.applyAngularImpulse(CGFloat.random(in: -0.06...0.06))
        }
        Task { @MainActor in
            HapticsManager.shared.beanCollision(impulse: 12)
        }
    }

    private func spawnBeanNode(item: BeanJarItem, fromTop: Bool) {
        let texture = beanTexture(for: item.skin)
        let beanWidth: CGFloat = 34
        let beanHeight: CGFloat = 25
        let node = SKSpriteNode(texture: texture, size: CGSize(width: beanWidth, height: beanHeight))
        node.name = "bean"
        node.userData = ["checkInId": item.id.uuidString]

        let minX = max(36, size.width * 0.22)
        let maxX = max(minX + 10, size.width * 0.78)
        let startX = CGFloat.random(in: minX...maxX)
        let startY = fromTop ? max(size.height - 26, 80) : CGFloat.random(in: 50...max(80, size.height * 0.6))
        node.position = CGPoint(x: startX, y: startY)
        node.zRotation = CGFloat.random(in: -0.9...0.9)

        let body = SKPhysicsBody(circleOfRadius: 13.5)
        body.mass = 0.08
        body.restitution = 0.32
        body.friction = 0.45
        body.linearDamping = 0.22
        body.angularDamping = 0.35
        body.categoryBitMask = beanCategory
        body.collisionBitMask = beanCategory | wallCategory
        body.contactTestBitMask = beanCategory | wallCategory
        node.physicsBody = body

        addChild(node)
    }

    // MARK: - Touch Selection & Physics Contacts

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)
        let hitNodes = nodes(at: location)

        if let beanNode = hitNodes.first(where: { $0.name == "bean" }),
           let idStr = beanNode.userData?["checkInId"] as? String,
           let uuid = UUID(uuidString: idStr) {
            // Tactile playful bounce on tapped bean
            beanNode.run(.sequence([
                .scale(to: 1.28, duration: 0.12),
                .scale(to: 1.0, duration: 0.16)
            ]))
            beanNode.physicsBody?.applyImpulse(CGVector(dx: 0, dy: 6))
            Task { @MainActor in
                HapticsManager.shared.selection()
                self.onSelectBean?(uuid)
            }
        }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let impulse = contact.collisionImpulse
        guard impulse > 1.8 else { return }
        Task { @MainActor in
            HapticsManager.shared.beanCollision(impulse: impulse)
        }
    }

    // MARK: - CoreMotion Gravity Tilt

    private func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            self.physicsWorld.gravity = CGVector(dx: gravity.x * 11.0, dy: gravity.y * 11.0)
        }
    }

    private func stopMotionUpdates() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
    }

    // MARK: - Tactile Neo-Skeuomorphic Coffee Bean Texture Renderer

    private func beanTexture(for skin: BeanSkin) -> SKTexture {
        if let cached = textureCache[skin] { return cached }

        let size = CGSize(width: 96, height: 72)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: 6, y: 6, width: size.width - 12, height: size.height - 12)
            let oval = UIBezierPath(ovalIn: rect)

            // Base bean body gradient
            let colors: [CGColor]
            let creaseColor: UIColor
            switch skin {
            case .lightRoast:
                colors = [UIColor(red: 0.86, green: 0.64, blue: 0.41, alpha: 1).cgColor,
                          UIColor(red: 0.65, green: 0.40, blue: 0.21, alpha: 1).cgColor]
                creaseColor = UIColor(red: 0.42, green: 0.24, blue: 0.11, alpha: 0.9)
            case .darkRoast:
                colors = [UIColor(red: 0.42, green: 0.25, blue: 0.16, alpha: 1).cgColor,
                          UIColor(red: 0.21, green: 0.11, blue: 0.07, alpha: 1).cgColor]
                creaseColor = UIColor(red: 0.10, green: 0.05, blue: 0.03, alpha: 0.95)
            case .latteSwirl:
                colors = [UIColor(red: 0.95, green: 0.90, blue: 0.82, alpha: 1).cgColor,
                          UIColor(red: 0.78, green: 0.63, blue: 0.48, alpha: 1).cgColor]
                creaseColor = UIColor(red: 0.50, green: 0.34, blue: 0.21, alpha: 0.85)
            case .specialCitrus:
                colors = [UIColor(red: 0.95, green: 0.67, blue: 0.30, alpha: 1).cgColor,
                          UIColor(red: 0.80, green: 0.42, blue: 0.17, alpha: 1).cgColor]
                creaseColor = UIColor(red: 0.99, green: 0.92, blue: 0.78, alpha: 0.9)
            }

            cg.saveGState()
            oval.addClip()
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
            }

            // Specular highlight arc top-left (FocusPomo glossy neo-skeuomorphic feel)
            UIColor.white.withAlphaComponent(0.32).setFill()
            let gloss = UIBezierPath(ovalIn: CGRect(x: rect.minX + 12, y: rect.minY + 7, width: rect.width * 0.48, height: rect.height * 0.28))
            gloss.fill()

            // Iconic S-shaped coffee bean center crease
            let crease = UIBezierPath()
            crease.move(to: CGPoint(x: rect.minX + 10, y: rect.midY + 2))
            crease.addCurve(
                to: CGPoint(x: rect.maxX - 10, y: rect.midY - 2),
                controlPoint1: CGPoint(x: rect.midX - 8, y: rect.midY - 12),
                controlPoint2: CGPoint(x: rect.midX + 8, y: rect.midY + 12)
            )
            creaseColor.setStroke()
            crease.lineWidth = 4.5
            crease.lineCapStyle = .round
            crease.stroke()
            cg.restoreGState()

            // Crisp soft outer rim
            UIColor.black.withAlphaComponent(0.16).setStroke()
            oval.lineWidth = 2.0
            oval.stroke()
        }

        let texture = SKTexture(image: image)
        textureCache[skin] = texture
        return texture
    }
}
