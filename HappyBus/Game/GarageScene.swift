import SpriteKit
import UIKit

/// Choosing the bus (design: "Happy Bus: выбор автобуса"). A garage with a turntable and no words:
/// the yellow arrows, a swipe or the little buses along the bottom change the bus, tapping the bus
/// honks, and the red (coral) button drives off to the map. The bus is built from the same layers as in the game.
final class GarageScene: SKScene, SafeAreaScene {
    var safeInsets: UIEdgeInsets = .zero { didSet { layout() } }
    var onGo: ((BusModel) -> Void)?
    var onBack: (() -> Void)?
    var onSettings: (() -> Void)?

    private let background = Art.sprite("garage_bg")
    private let back = SKNode()
    /// Sound settings for the parent, next to the back button.
    private let gear = SKNode()
    private let go = SKNode()
    private let prevButton = SKNode()
    private let nextButton = SKNode()
    /// The strip of little buses: a card per bus, the picked one pops up yellow and points at the bus.
    private var thumbs: [SKNode] = []
    private var thumbCards: [SKSpriteNode] = []
    private var thumbBuses: [SKNode] = []
    private let pointer = SKNode()
    private var cardSize = CGSize.zero
    /// Background scale: the garage picture covers the screen and keeps its bottom (the strip) in view.
    private var kb: CGFloat = 1

    /// The bus on the turntable: `rig` stands on the floor (so it squashes from the wheels), the art rides in it.
    private var rig: SKNode?
    private var rigWheels: [SKSpriteNode] = []
    private var rigArt: BusArt?

    private var index = BusModel.all.firstIndex { $0.id == BusModel.current.id } ?? 0
    private var busy = false
    private var leaving = false
    private var touchStart: CGPoint?
    private var isSetUp = false
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled

    /// Bus scale on the turntable, as in the design (0.86 of the 320-wide picture).
    static let scale: CGFloat = 0.86
    /// Design y of the floor line under the wheels (844 × 390 design, y down).
    static let floorY: CGFloat = 284
    /// The strip in the design: x 20…824, y 324…378, 6 points between the cards.
    static let strip = CGRect(x: 20, y: 324, width: 804, height: 54)

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = UIColor(hex: 0xFFF1DC)
        background.zPosition = 0
        addChild(background)

        makeRound(back, radius: 24, fill: Palette.paper) { arrow(pointingLeft: true, size: 10) }
        makeRound(gear, radius: 24, fill: Palette.paper) {
            let g = Art.sprite("btn_gear")
            g.size = CGSize(width: 30, height: 30)
            return g
        }
        makeRound(go, radius: 33, fill: Palette.coral) { playTriangle() }
        makeRound(prevButton, radius: 30, fill: Palette.yellow) { arrow(pointingLeft: true, size: 12) }
        makeRound(nextButton, radius: 30, fill: Palette.yellow) { arrow(pointingLeft: false, size: 12) }

        for model in BusModel.all {
            let t = SKNode()
            let card = SKSpriteNode()
            t.addChild(card)
            let mini = miniBus(model)
            mini.zPosition = 1
            t.addChild(mini)
            t.zPosition = 6
            addChild(t)
            thumbs.append(t)
            thumbCards.append(card)
            thumbBuses.append(mini)
        }
        pointer.zPosition = 2

        layout()
        showBus(index, from: 0)

        // Debug aid: `-autosettings YES` opens the sound settings.
        if UserDefaults.standard.bool(forKey: "autosettings") {
            run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in self?.leaving = true; self?.onSettings?() }]))
        }
        // Debug aid: `-autobus london` picks a bus and drives off on its own.
        if let id = UserDefaults.standard.string(forKey: "autobus"), let i = BusModel.all.firstIndex(where: { $0.id == id }) {
            run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in self?.select(i, dir: 1) },
                           .wait(forDuration: 2.0), .run { [weak self] in self?.drive() }]))
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layout()
    }

    // MARK: Layout

    /// Design point (844 × 390, y down) to scene point: centred horizontally, standing on the bottom edge.
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: size.width / 2 + (x - 422) * kb, y: (390 - y) * kb)
    }

    private var busX: CGFloat { size.width / 2 }
    private var floor: CGFloat { point(0, Self.floorY).y }

    private func layout() {
        guard isSetUp else { return }
        kb = max(size.width / 844, size.height / 390)
        background.size = CGSize(width: 844 * kb, height: 390 * kb)
        background.position = CGPoint(x: size.width / 2, y: 195 * kb)

        let left = max(safeInsets.left, 12), right = max(safeInsets.right, 12)
        let top = size.height - max(safeInsets.top, 6)
        back.position = CGPoint(x: left + 28, y: top - 32)
        gear.position = CGPoint(x: back.position.x + 62, y: back.position.y)
        go.position = CGPoint(x: size.width - right - 37, y: top - 39)
        let arrowY = point(0, 180).y
        prevButton.position = CGPoint(x: max(left + 34, point(78, 0).x), y: arrowY)
        nextButton.position = CGPoint(x: min(size.width - right - 34, point(766, 0).x), y: arrowY)

        // The strip of little buses sits in the cream pill at the bottom of the garage picture.
        let n = CGFloat(thumbs.count), gap = 6 * kb
        let stripWidth = min(Self.strip.width * kb, size.width - 16)
        let w = (stripWidth - gap * (n - 1)) / n, h = Self.strip.height * kb
        let x0 = size.width / 2 - stripWidth / 2
        let y = point(0, Self.strip.midY).y
        if cardSize != CGSize(width: w, height: h) {
            cardSize = CGSize(width: w, height: h)
            cardTextures = [false: cardTexture(selected: false), true: cardTexture(selected: true)]
            buildPointer()
        }
        for (i, t) in thumbs.enumerated() {
            t.position = CGPoint(x: x0 + w / 2 + CGFloat(i) * (w + gap), y: y)
            fitMini(i)
        }
        syncThumbs(animated: false)
        if let rig, !busy { rig.position = CGPoint(x: busX, y: floor) }
    }

    // MARK: Pieces

    private func makeRound(_ node: SKNode, radius r: CGFloat, fill: UIColor, icon: () -> SKNode) {
        let shadow = SKShapeNode(circleOfRadius: r)
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        shadow.position.y = -5
        let circle = SKShapeNode(circleOfRadius: r)
        circle.fillColor = fill
        circle.strokeColor = Palette.plum
        circle.lineWidth = 4
        let i = icon()
        for n in [shadow, circle, i] { node.addChild(n) }
        node.userData = ["r": r]
        node.zPosition = 10
        addChild(node)
    }

    private func arrow(pointingLeft: Bool, size a: CGFloat) -> SKNode {
        let d: CGFloat = pointingLeft ? 1 : -1
        let p = CGMutablePath()
        p.addLines(between: [CGPoint(x: d * a * 0.5, y: a), CGPoint(x: -d * a * 0.5, y: 0), CGPoint(x: d * a * 0.5, y: -a)])
        let s = SKShapeNode(path: p)
        s.strokeColor = Palette.plum
        s.lineWidth = 5
        s.lineCap = .round
        s.lineJoin = .round
        return s
    }

    private func playTriangle() -> SKNode {
        let p = CGMutablePath()
        p.addLines(between: [CGPoint(x: -9, y: 14), CGPoint(x: 15, y: 0), CGPoint(x: -9, y: -14)])
        p.closeSubpath()
        let s = SKShapeNode(path: p)
        s.fillColor = Palette.paper
        s.strokeColor = Palette.plum
        s.lineWidth = 3.5
        s.lineJoin = .round
        return s
    }

    private var cardTextures: [Bool: SKTexture] = [:]

    /// A card of the strip, as in the design: sky-blue with a little lilac floor at the bottom,
    /// or all yellow for the picked bus; a plum border with round corners.
    private func cardTexture(selected: Bool) -> SKTexture {
        let size = cardSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
            let shape = UIBezierPath(roundedRect: rect, cornerRadius: 14)
            ctx.cgContext.saveGState()
            shape.addClip()
            if selected {
                Palette.yellow.setFill()
                UIRectFill(rect)
            } else {
                UIColor(hex: 0xE4F4FC).setFill()
                UIRectFill(rect)
                Palette.plum.setFill()
                UIRectFill(CGRect(x: 0, y: size.height - 8, width: size.width, height: 2))
                UIColor(hex: 0x9C92BE).setFill()
                UIRectFill(CGRect(x: 0, y: size.height - 6, width: size.width, height: 6))
            }
            ctx.cgContext.restoreGState()
            Palette.plum.setStroke()
            shape.lineWidth = 3
            shape.stroke()
        }
        return SKTexture(image: image)
    }

    /// The little arrow on top of the picked card that points up at the bus, and the card's shadow.
    private func buildPointer() {
        pointer.removeAllChildren()
        let top = cardSize.height / 2
        let p = CGMutablePath()
        p.addLines(between: [CGPoint(x: -9, y: top - 1.5), CGPoint(x: 0, y: top + 8.5), CGPoint(x: 9, y: top - 1.5)])
        let arrow = SKShapeNode(path: p)
        arrow.fillColor = Palette.yellow
        arrow.strokeColor = Palette.plum
        arrow.lineWidth = 3
        arrow.lineJoin = .round
        arrow.zPosition = 2
        pointer.addChild(arrow)
        // Hide the card's border under the arrow, so the arrow grows out of the card.
        let gapFill = SKSpriteNode(color: Palette.yellow, size: CGSize(width: 13, height: 4))
        gapFill.position = CGPoint(x: 0, y: top - 1.5)
        gapFill.zPosition = 1
        pointer.addChild(gapFill)
        let shadow = SKShapeNode(rect: CGRect(x: -cardSize.width / 2 + 1.5, y: -cardSize.height / 2 - 4,
                                              width: cardSize.width - 3, height: cardSize.height),
                                 cornerRadius: 14)
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        shadow.zPosition = -3
        pointer.addChild(shadow)
    }

    /// The bus picture for the strip: the design's preview, with passengers.
    private func miniBus(_ model: BusModel) -> SKNode {
        let node = SKNode()
        let p = Art.sprite("bus_\(model.id)_preview")
        p.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.addChild(p)
        node.userData = ["h": p.size.height]
        return node
    }

    /// Fits bus i into its card: inside the border and padding, standing on the card's floor.
    private func fitMini(_ i: Int) {
        let mini = thumbBuses[i]
        let h = mini.userData?["h"] as? CGFloat ?? 204
        let k = min((cardSize.width - 12) / 320, (cardSize.height - 17) / h)
        mini.setScale(k)
        mini.position = CGPoint(x: 0, y: -cardSize.height / 2 + 10)
    }

    private func syncThumbs(animated: Bool = true) {
        let base = point(0, Self.strip.midY).y
        for (i, t) in thumbs.enumerated() {
            let on = i == index
            thumbCards[i].texture = cardTextures[on]
            thumbCards[i].size = cardSize
            t.zPosition = on ? 7 : 6
            t.removeAction(forKey: "lift")
            let y = base + (on ? cardSize.height * 0.16 : 0), scale: CGFloat = on ? 1.16 : 1
            if animated && !reduceMotion {
                let up = SKAction.group([.moveTo(y: y + (on ? 3 : 0), duration: 0.12), .scale(to: scale + (on ? 0.05 : 0), duration: 0.12)])
                let settle = SKAction.group([.moveTo(y: y, duration: 0.08), .scale(to: scale, duration: 0.08)])
                t.run(.sequence([up, settle]), withKey: "lift")
            } else {
                t.position.y = y
                t.setScale(scale)
            }
        }
        pointer.removeFromParent()
        if thumbs.indices.contains(index) { thumbs[index].addChild(pointer) }
    }

    // MARK: The bus on the turntable

    private func buildRig(_ model: BusModel) -> SKNode {
        let s = Self.scale
        let rig = SKNode()
        rig.zPosition = 5
        let art = BusArt(model, scale: s)
        // The art's origin is 60 design points above the wheel centres; the wheels touch the floor (radius 27).
        art.node.position = CGPoint(x: 0, y: (60 + 27) * s)
        rig.addChild(art.node)
        rigWheels = art.wheelCenters.map { c in
            let w = Art.sprite(model.wheel, scale: s)
            w.position = CGPoint(x: c.x, y: c.y + art.node.position.y)
            w.zPosition = 4
            rig.addChild(w)
            return w
        }
        rigArt = art
        return rig
    }

    /// Brings bus i in. `dir` 1 rolls it in from the left, -1 from the right, 0 shows it at once.
    private func showBus(_ i: Int, from dir: CGFloat) {
        let rig = buildRig(BusModel.all[i])
        self.rig = rig
        addChild(rig)
        guard dir != 0, !reduceMotion else {
            rig.position = CGPoint(x: busX, y: floor)
            busy = false
            return
        }
        let distance = size.width / 2 + 220
        rig.position = CGPoint(x: busX - dir * distance, y: floor)
        let duration = 0.52
        let move = SKAction.moveTo(x: busX, duration: duration)
        move.timingMode = .easeOut
        spinWheels(by: dir * distance, duration: duration, mode: .easeOut)
        rig.run(.sequence([move, .run { [weak self] in self?.arrive() }]))
    }

    private func spinWheels(by dx: CGFloat, duration: TimeInterval, mode: SKActionTimingMode) {
        for w in rigWheels {
            let spin = SKAction.rotate(byAngle: -dx / (27 * Self.scale), duration: duration)
            spin.timingMode = mode
            w.run(spin)
        }
    }

    /// A little bounce on arrival, then the door opens and closes: "hello!".
    private func arrive() {
        guard let rig, let art = rigArt else { return }
        rig.run(.sequence([.scaleX(to: 1.02, y: 0.95, duration: 0.1),
                           .scaleX(to: 0.99, y: 1.03, duration: 0.12),
                           .scale(to: 1, duration: 0.1)]))
        let open = SKAction.customAction(withDuration: 0.26) { _, t in art.setDoor(sin(t / 0.26 * .pi / 2)) }
        let close = SKAction.customAction(withDuration: 0.26) { _, t in art.setDoor(cos(t / 0.26 * .pi / 2)) }
        Sound.shared.play("door", volume: 0.5)
        rig.run(.sequence([.wait(forDuration: 0.3), open, .wait(forDuration: 0.25), close,
                           .run { [weak self] in self?.busy = false }]))
    }

    /// Changes to bus i: the old one drives away in `dir`, the new one comes in behind it.
    private func select(_ i: Int, dir: CGFloat) {
        guard !busy, !leaving, i != index else { return }
        busy = true
        index = i
        BusModel.current = BusModel.all[i]
        UserDefaults.standard.set(BusModel.current.id, forKey: "bus")
        syncThumbs()
        Sound.shared.play("pop", volume: 0.6)
        guard let old = rig, !reduceMotion else {
            rig?.removeFromParent()
            showBus(i, from: 0)
            return
        }
        let distance = size.width / 2 + 260
        let away = SKAction.moveBy(x: dir * distance, y: 0, duration: 0.42)
        away.timingMode = .easeIn
        spinWheels(by: dir * distance, duration: 0.42, mode: .easeIn)
        old.run(.sequence([away, .removeFromParent()]))
        run(.sequence([.wait(forDuration: 0.3), .run { [weak self] in self?.showBus(i, from: dir) }]))
    }

    private func honk() {
        guard !busy, let rig else { return }
        Sound.shared.play("horn", volume: 0.8)
        rig.removeAction(forKey: "honk")
        rig.run(.sequence([.scaleX(to: 1.04, y: 0.93, duration: 0.08),
                           .scaleX(to: 0.97, y: 1.05, duration: 0.1),
                           .scaleX(to: 1.01, y: 0.98, duration: 0.08),
                           .scale(to: 1, duration: 0.08)]), withKey: "honk")
    }

    /// The red (coral) button: honk and drive off to the right, then the map opens.
    private func drive() {
        guard !busy, !leaving, let rig else { return }
        leaving = true
        Sound.shared.play("horn", volume: 0.8)
        let distance = size.width / 2 + 300
        let away = SKAction.moveBy(x: distance, y: 0, duration: reduceMotion ? 0.2 : 0.9)
        away.timingMode = .easeIn
        spinWheels(by: distance, duration: 0.9, mode: .easeIn)
        let model = BusModel.all[index]
        rig.run(.sequence([away, .run { [weak self] in self?.onGo?(model) }]))
        press(go)
    }

    private func press(_ node: SKNode) {
        node.run(.sequence([.moveBy(x: 0, y: -4, duration: 0.06), .moveBy(x: 0, y: 4, duration: 0.1)]))
    }

    // MARK: Touches

    private func hits(_ node: SKNode, _ p: CGPoint) -> Bool {
        let r = node.userData?["r"] as? CGFloat ?? 30
        return hypot(p.x - node.position.x, p.y - node.position.y) < r + 10
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = touches.first?.location(in: self)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let start = touchStart, !leaving else { return }
        touchStart = nil
        let p = t.location(in: self)
        let n = BusModel.all.count
        if abs(p.x - start.x) > 50 {
            // Swipe left: the bus drives off forwards and the next one rolls in, as in the design.
            let d: CGFloat = p.x < start.x ? 1 : -1
            select((index + Int(d) + n) % n, dir: d)
            return
        }
        if hits(back, p) {
            Sound.shared.play("pop", volume: 0.7)
            press(back)
            leaving = true
            onBack?()
        } else if hits(gear, p) {
            Sound.shared.play("pop", volume: 0.7)
            press(gear)
            leaving = true
            onSettings?()
        } else if hits(go, p) {
            drive()
        } else if hits(prevButton, p) {
            press(prevButton)
            select((index + n - 1) % n, dir: -1)
        } else if hits(nextButton, p) {
            press(nextButton)
            select((index + 1) % n, dir: 1)
        } else if let i = thumbs.firstIndex(where: { abs($0.position.x - p.x) < cardSize.width / 2 + 3
                                                    && abs($0.position.y - p.y) < cardSize.height / 2 + 6 }) {
            select(i, dir: i > index ? 1 : -1)
        } else if abs(p.x - busX) < 150, p.y > floor - 10, p.y < floor + 200 {
            honk()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = nil
    }
}
