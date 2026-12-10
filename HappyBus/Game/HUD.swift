import SpriteKit
import UIKit

/// On-screen controls, attached to the camera. No words: only shapes, icons and numbers.
/// Left half of the screen = brake, right half = gas, yellow circle = the verse action (horn),
/// small button top left = pause for the parent (hold 2 seconds).
final class HUD: SKNode {
    private enum Role { case gas, brake, verse, pause }

    var onVerse: (() -> Void)?
    var onPause: (() -> Void)?
    var onResume: (() -> Void)?

    private(set) var gasHeld = false
    private(set) var brakeHeld = false

    private var roles: [ObjectIdentifier: Role] = [:]
    private let brake = HUD.pedal(color: Palette.coral, pointsRight: false)
    private let gas = HUD.pedal(color: Palette.green, pointsRight: true)
    private let verse = HUD.verseButton()
    private let pause = HUD.pauseButton()
    private let pauseRing = SKShapeNode()
    private let passengerBadge: SKNode
    private let noteBadge: SKNode
    private let passengerLabel = HUD.number()
    private let noteLabel = HUD.number()
    private let overlay = HUD.pauseOverlay()
    private var size = CGSize(width: 844, height: 390)

    static let pedalSize: CGFloat = 92
    static let verseRadius: CGFloat = 44

    override init() {
        passengerBadge = HUD.badge(icon: SKSpriteNode(texture: Art.personIcon, size: CGSize(width: 26, height: 26)), label: passengerLabel)
        noteBadge = HUD.badge(icon: SKSpriteNode(texture: Art.note, size: CGSize(width: 22, height: 27)), label: noteLabel)
        super.init()
        zPosition = Z.hud
        for n in [brake, gas, verse, pause, passengerBadge, noteBadge] { addChild(n) }
        pauseRing.strokeColor = Palette.yellow
        pauseRing.lineWidth = 5
        pauseRing.lineCap = .round
        pauseRing.zPosition = 2
        pause.addChild(pauseRing)
        overlay.isHidden = true
        overlay.zPosition = Z.overlay - Z.hud
        addChild(overlay)
        setCounts(passengers: 0, notes: 0, bump: false)
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    // MARK: Layout

    func layout(size: CGSize, insets: UIEdgeInsets) {
        self.size = size
        let margin: CGFloat = 18
        let left = -size.width / 2 + max(insets.left, 12) + margin
        let right = size.width / 2 - max(insets.right, 12) - margin
        let bottom = -size.height / 2 + max(insets.bottom, 4) + margin
        let top = size.height / 2 - max(insets.top, 4) - margin
        let half = Self.pedalSize / 2
        brake.position = CGPoint(x: left + half, y: bottom + half + 6)
        gas.position = CGPoint(x: right - half, y: bottom + half + 6)
        verse.position = CGPoint(x: gas.position.x, y: gas.position.y + half + Self.verseRadius + 22)
        pause.position = CGPoint(x: left + 22, y: top - 22)
        noteBadge.position = CGPoint(x: right - 52, y: top - 20)
        passengerBadge.position = CGPoint(x: noteBadge.position.x - 112, y: top - 20)
        (overlay.childNode(withName: "dim") as? SKSpriteNode)?.size = CGSize(width: size.width + 40, height: size.height + 40)
    }

    /// Where bonus notes fly to, in HUD coordinates.
    var noteTarget: CGPoint { CGPoint(x: noteBadge.position.x - 30, y: noteBadge.position.y) }

    // MARK: Counters

    func setCounts(passengers: Int, notes: Int, bump: Bool = true) {
        let oldP = passengerLabel.text, oldN = noteLabel.text
        passengerLabel.text = "\(passengers)"
        noteLabel.text = "\(notes)"
        guard bump else { return }
        if oldP != passengerLabel.text { Self.bump(passengerBadge) }
        if oldN != noteLabel.text { Self.bump(noteBadge) }
    }

    private static func bump(_ n: SKNode) {
        n.removeAction(forKey: "bump")
        n.run(.sequence([.scale(to: 1.18, duration: 0.08), .scale(to: 1, duration: 0.14)]), withKey: "bump")
    }

    // MARK: Touches

    var isShowingPause: Bool { !overlay.isHidden }

    func showPause(_ show: Bool) {
        overlay.isHidden = !show
        if show { roles.removeAll(); refreshHeld() }
    }

    func touchesBegan(_ touches: Set<UITouch>) {
        for t in touches {
            let p = t.location(in: self)
            if isShowingPause {
                onResume?()
                continue
            }
            let role: Role
            if hypot(p.x - pause.position.x, p.y - pause.position.y) < 40 {
                role = .pause
                startPauseHold()
            } else if hypot(p.x - verse.position.x, p.y - verse.position.y) < Self.verseRadius + 14 {
                role = .verse
                press(verse, true)
                onVerse?()
            } else {
                role = p.x < 0 ? .brake : .gas
            }
            roles[ObjectIdentifier(t)] = role
        }
        refreshHeld()
    }

    func touchesMoved(_ touches: Set<UITouch>) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let role = roles[id], role == .gas || role == .brake else { continue }
            roles[id] = t.location(in: self).x < 0 ? .brake : .gas
        }
        refreshHeld()
    }

    func touchesEnded(_ touches: Set<UITouch>) {
        for t in touches {
            let role = roles.removeValue(forKey: ObjectIdentifier(t))
            if role == .pause { cancelPauseHold() }
            if role == .verse { press(verse, false) }
        }
        refreshHeld()
    }

    func releaseAll() {
        roles.removeAll()
        cancelPauseHold()
        press(verse, false)
        refreshHeld()
    }

    private func refreshHeld() {
        gasHeld = roles.values.contains(.gas)
        brakeHeld = roles.values.contains(.brake)
        press(gas, gasHeld)
        press(brake, brakeHeld)
    }

    private func press(_ button: SKNode, _ down: Bool) {
        button.childNode(withName: "face")?.position.y = down ? -5 : 0
    }

    private func startPauseHold() {
        let duration: TimeInterval = 2
        pauseRing.run(.sequence([
            .customAction(withDuration: duration) { node, elapsed in
                let f = elapsed / CGFloat(duration)
                let path = UIBezierPath(arcCenter: .zero, radius: 27, startAngle: .pi / 2,
                                        endAngle: .pi / 2 - 2 * .pi * f, clockwise: false)
                (node as? SKShapeNode)?.path = path.cgPath
            },
            .run { [weak self] in
                self?.pauseRing.path = nil
                self?.onPause?()
            },
        ]), withKey: "hold")
    }

    private func cancelPauseHold() {
        pauseRing.removeAction(forKey: "hold")
        pauseRing.path = nil
    }

    // MARK: Drawing

    private static func pedal(color: UIColor, pointsRight: Bool) -> SKNode {
        let node = SKNode()
        let rect = CGRect(x: -pedalSize / 2, y: -pedalSize / 2, width: pedalSize, height: pedalSize)
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -6), cornerRadius: 26)
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let face = SKShapeNode(rect: rect, cornerRadius: 26)
        face.name = "face"
        face.fillColor = color
        face.strokeColor = Palette.plum
        face.lineWidth = 4
        face.zPosition = 1
        let arrow = UIBezierPath()
        let d: CGFloat = pointsRight ? 1 : -1
        arrow.move(to: CGPoint(x: -8 * d, y: 20))
        arrow.addLine(to: CGPoint(x: 12 * d, y: 0))
        arrow.addLine(to: CGPoint(x: -8 * d, y: -20))
        let icon = SKShapeNode(path: arrow.cgPath)
        icon.strokeColor = Palette.paper
        icon.lineWidth = 10
        icon.lineCap = .round
        icon.lineJoin = .round
        icon.zPosition = 1
        face.addChild(icon)
        node.addChild(face)
        return node
    }

    private static func verseButton() -> SKNode {
        let node = SKNode()
        let shadow = SKShapeNode(circleOfRadius: verseRadius)
        shadow.position.y = -5
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let face = SKShapeNode(circleOfRadius: verseRadius)
        face.name = "face"
        face.fillColor = Palette.yellow
        face.strokeColor = Palette.plum
        face.lineWidth = 4
        face.zPosition = 1
        // A little horn with sound waves.
        let horn = UIBezierPath()
        horn.move(to: CGPoint(x: -18, y: 6))
        horn.addLine(to: CGPoint(x: -8, y: 6))
        horn.addLine(to: CGPoint(x: 6, y: 16))
        horn.addLine(to: CGPoint(x: 6, y: -16))
        horn.addLine(to: CGPoint(x: -8, y: -6))
        horn.addLine(to: CGPoint(x: -18, y: -6))
        horn.close()
        let hornNode = SKShapeNode(path: horn.cgPath)
        hornNode.fillColor = Palette.coral
        hornNode.strokeColor = Palette.plum
        hornNode.lineWidth = 3.5
        hornNode.lineJoin = .round
        hornNode.zPosition = 1
        face.addChild(hornNode)
        for (i, r) in [CGFloat(9), 17].enumerated() {
            let wave = UIBezierPath(arcCenter: CGPoint(x: 6, y: 0), radius: r, startAngle: -0.7, endAngle: 0.7, clockwise: true)
            let w = SKShapeNode(path: wave.cgPath)
            w.position.x = 4
            w.strokeColor = Palette.plum
            w.lineWidth = 3.5
            w.lineCap = .round
            w.zPosition = 1
            w.alpha = i == 0 ? 1 : 0.7
            face.addChild(w)
        }
        node.addChild(face)
        return node
    }

    private static func pauseButton() -> SKNode {
        let node = SKNode()
        let face = SKShapeNode(circleOfRadius: 20)
        face.name = "face"
        face.fillColor = Palette.paper.withAlphaComponent(0.85)
        face.strokeColor = Palette.plum
        face.lineWidth = 3
        for x in [CGFloat(-5), 5] {
            let bar = SKShapeNode(rect: CGRect(x: x - 2.5, y: -8, width: 5, height: 16), cornerRadius: 2)
            bar.fillColor = Palette.plum
            bar.strokeColor = .clear
            bar.zPosition = 1
            face.addChild(bar)
        }
        node.addChild(face)
        return node
    }

    private static func pauseOverlay() -> SKNode {
        let node = SKNode()
        let dim = SKSpriteNode(color: Palette.plum.withAlphaComponent(0.45), size: CGSize(width: 1200, height: 500))
        dim.name = "dim"
        node.addChild(dim)
        let button = SKShapeNode(circleOfRadius: 64)
        button.fillColor = Palette.green
        button.strokeColor = Palette.plum
        button.lineWidth = 5
        button.zPosition = 1
        let play = UIBezierPath()
        play.move(to: CGPoint(x: -16, y: 26))
        play.addLine(to: CGPoint(x: 28, y: 0))
        play.addLine(to: CGPoint(x: -16, y: -26))
        play.close()
        let tri = SKShapeNode(path: play.cgPath)
        tri.fillColor = Palette.paper
        tri.strokeColor = Palette.plum
        tri.lineWidth = 4
        tri.lineJoin = .round
        tri.zPosition = 1
        button.addChild(tri)
        node.addChild(button)
        return node
    }

    private static func number() -> SKLabelNode {
        let l = SKLabelNode()
        l.horizontalAlignmentMode = .left
        l.verticalAlignmentMode = .center
        l.fontColor = Palette.plum
        l.fontSize = 22
        l.fontName = roundedFontName
        l.zPosition = 1
        return l
    }

    private static let roundedFontName: String = {
        let base = UIFont.systemFont(ofSize: 22, weight: .black)
        if let d = base.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: d, size: 22).fontName }
        return base.fontName
    }()

    private static func badge(icon: SKSpriteNode, label: SKLabelNode) -> SKNode {
        let node = SKNode()
        let pill = SKShapeNode(rect: CGRect(x: -48, y: -19, width: 96, height: 38), cornerRadius: 19)
        pill.fillColor = Palette.paper
        pill.strokeColor = Palette.plum
        pill.lineWidth = 3
        node.addChild(pill)
        icon.position = CGPoint(x: -26, y: 0)
        icon.zPosition = 1
        node.addChild(icon)
        label.position = CGPoint(x: -8, y: 0)
        node.addChild(label)
        return node
    }
}
