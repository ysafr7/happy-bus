import SpriteKit
import UIKit

/// Loading scene shown right after the iOS launch screen (design: "Happy Bus: заставка загрузки").
/// The loading bar is a road: the bus drives along it with the real loading progress to a stop,
/// the bunny and the girl get on, and a big Play button pops up. It stays at least 1.5 s.
final class SplashScene: SKScene {
    var safeInsets: UIEdgeInsets = .zero
    var onPlay: (() -> Void)?

    private enum Phase { case loading, arriving, ready }
    private var phase = Phase.loading

    // Scene parts
    private let rays = SKShapeNode()
    private var hills: [(tiles: [SKSpriteNode], period: CGFloat)] = []
    private let grass = SKSpriteNode(color: UIColor(hex: 0x7DCF5A), size: CGSize(width: 10, height: 12))
    private let logo = Art.sprite("logo_happybus")
    private let road = SKShapeNode()
    private var dashes: [SKSpriteNode] = []
    private let bus = SKNode()
    private let rig = SKNode()
    private var wheels: [SKSpriteNode] = []
    private let doorLeft = Art.sprite("door_left_yellow", scale: busScale)
    private let doorRight = Art.sprite("door_right_yellow", scale: busScale)
    private let stopSign = Art.sprite("stop_sign", scale: 0.8)
    private let bunny = Art.sprite("bunny_wave", scale: paxScale)
    private let girl = Art.sprite("girl_stand", scale: paxScale)
    private var notes: [SKSpriteNode] = []
    private let play = SKNode()

    // Loading
    private var progress: CGFloat = 0
    private var tasksDone = 0
    private var tasksTotal = 1
    private var elapsed: CGFloat = 0
    private var lastTime: TimeInterval = 0
    private var waveTimer: CGFloat = 0
    private var waveFrame = false
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled
    private let autoplay = UserDefaults.standard.bool(forKey: "autoplay")
    private var isSetUp = false

    private static let busScale: CGFloat = 120.0 / 320.0
    private static let paxScale: CGFloat = 35.0 / 56.0
    private static let minDuration: CGFloat = 1.5

    private var isPad: Bool { size.width / size.height < 1.6 }

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = Palette.sky
        build()
        layout()
        startLoading()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if isSetUp { layout() }
    }

    private func build() {
        // Sun rays: 18 light-blue wedges of 10°, one every 20°, turning once a minute.
        let path = CGMutablePath()
        let r: CGFloat = 1400
        for i in 0..<18 {
            let a0 = CGFloat(i) * .pi / 9, a1 = a0 + .pi / 18
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: r * cos(a0), y: r * sin(a0)))
            path.addLine(to: CGPoint(x: r * cos(a1), y: r * sin(a1)))
            path.closeSubpath()
        }
        rays.path = path
        rays.fillColor = UIColor(hex: 0xA9DFF8)
        rays.strokeColor = .clear
        rays.zPosition = -10
        addChild(rays)
        if !reduceMotion { rays.run(.repeatForever(.rotate(byAngle: -2 * .pi, duration: 60))) }

        for (name, period, z) in [("bg2_far_hills", CGFloat(120), CGFloat(-9)), ("splash_near_hills", 50, -8)] {
            let tiles = (0..<2).map { _ -> SKSpriteNode in
                let s = Art.sprite(name)
                s.anchorPoint = .zero
                s.zPosition = z
                addChild(s)
                return s
            }
            hills.append((tiles, period))
        }
        grass.anchorPoint = .zero
        grass.zPosition = -7
        addChild(grass)

        logo.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        logo.zPosition = 5
        addChild(logo)
        if !reduceMotion {
            let up = SKAction.group([.scale(to: 1.04, duration: 0.6), .rotate(toAngle: .pi / 180, duration: 0.6)])
            let down = SKAction.group([.scale(to: 1, duration: 0.6), .rotate(toAngle: 0, duration: 0.6)])
            up.timingMode = .easeInEaseOut
            down.timingMode = .easeInEaseOut
            logo.run(.repeatForever(.sequence([up, down])))
        }

        road.fillColor = UIColor(hex: 0x7A6E96)
        road.strokeColor = Palette.plum
        road.lineWidth = 4
        road.zPosition = 1
        addChild(road)

        stopSign.anchorPoint = .zero
        stopSign.zPosition = 3
        addChild(stopSign)
        for p in [bunny, girl] {
            p.anchorPoint = .zero
            p.zPosition = 4
            addChild(p)
        }

        buildBus()
        buildNotes()
        buildPlay()
    }

    private func busLocal(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: (x - 160) * Self.busScale, y: (100 - y) * Self.busScale)
    }

    private func buildBus() {
        let k = Self.busScale
        bus.zPosition = 10
        addChild(bus)
        bus.addChild(rig)
        rig.addChild(Art.sprite("body_yellow", scale: k))
        for (kind, x) in [("girl", CGFloat(30)), ("boy", 84), ("gran", 190)] {
            let seat = Art.sprite(kind + "_seat", scale: k)
            seat.position = busLocal(x + 24, 72)
            seat.zPosition = 1
            rig.addChild(seat)
        }
        let driver = Art.sprite("driver", scale: k)
        driver.position = busLocal(276, 72)
        driver.zPosition = 1
        rig.addChild(driver)
        let shine = Art.sprite("glass_shine", scale: k)
        shine.zPosition = 2
        rig.addChild(shine)
        doorLeft.position = busLocal(150.5, 101)
        doorRight.position = busLocal(170.5, 101)
        for d in [doorLeft, doorRight] { d.zPosition = 3; rig.addChild(d) }
        if !reduceMotion {
            rig.run(.repeatForever(.sequence([.moveBy(x: 0, y: 1, duration: 0.175), .moveBy(x: 0, y: -1, duration: 0.175)])),
                    withKey: "rumble")
        }
        for x in [CGFloat(82), 244] {
            let w = Art.sprite("wheel", scale: k)
            w.position = busLocal(x, 160)
            w.zPosition = 4
            w.run(.repeatForever(.rotate(byAngle: -2 * .pi, duration: 0.6)), withKey: "roll")
            bus.addChild(w)
            wheels.append(w)
        }
    }

    private func buildNotes() {
        guard !reduceMotion else { return }
        let spec: [(CGFloat, CGFloat, UIColor, Double)] = [
            (0.14, 0.62, Palette.lavender, 0), (0.30, 0.70, Palette.yellow, 1.3), (0.50, 0.66, Palette.green, 2.1),
            (0.70, 0.68, Palette.coral, 0.7), (0.86, 0.60, Palette.lavender, 2.8),
        ]
        for (x, y, color, delay) in spec {
            let n = SKSpriteNode(texture: Art.note(color), size: CGSize(width: 30, height: 36))
            n.anchorPoint = CGPoint(x: 0, y: 1)
            n.userData = ["x": x, "y": y]
            n.alpha = 0
            n.zPosition = 6
            addChild(n)
            notes.append(n)
            let cycle = SKAction.sequence([
                .run { [weak self, weak n] in if let n { self?.placeNote(n) } },
                .group([
                    .sequence([.fadeIn(withDuration: 0.6), .fadeOut(withDuration: 3.4)]),
                    { let m = SKAction.moveBy(x: 10, y: 120, duration: 4); m.timingMode = .easeIn; return m }(),
                ]),
            ])
            n.run(.sequence([.wait(forDuration: delay), .repeatForever(cycle)]))
        }
    }

    private func placeNote(_ n: SKSpriteNode) {
        let x = n.userData?["x"] as? CGFloat ?? 0, y = n.userData?["y"] as? CGFloat ?? 0
        n.position = CGPoint(x: x * size.width, y: size.height * (1 - y))
    }

    private func buildPlay() {
        let r: CGFloat = 48
        let shadow = SKShapeNode(circleOfRadius: r)
        shadow.position.y = -8
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        play.addChild(shadow)
        let face = SKShapeNode(circleOfRadius: r)
        face.name = "face"
        face.fillColor = Palette.coral
        face.strokeColor = Palette.plum
        face.lineWidth = 5
        face.zPosition = 1
        let tri = UIBezierPath()
        tri.move(to: CGPoint(x: -8, y: 14))
        tri.addLine(to: CGPoint(x: 14, y: 0))
        tri.addLine(to: CGPoint(x: -8, y: -14))
        tri.close()
        let icon = SKShapeNode(path: tri.cgPath)
        icon.position.x = 2
        icon.fillColor = Palette.paper
        icon.strokeColor = Palette.plum
        icon.lineWidth = 3
        icon.lineJoin = .round
        icon.zPosition = 1
        face.addChild(icon)
        play.addChild(face)
        play.zPosition = 20
        play.setScale(0)
        addChild(play)
    }

    // MARK: - Layout (scene is 390 pt tall; positions follow the design's percentages)

    private var stopX: CGFloat { size.width * 0.8 }

    private func layout() {
        let w = size.width, h = size.height
        rays.position = CGPoint(x: w / 2, y: h - ((isPad ? 0.16 : 0.10) * h + 95))
        grass.size = CGSize(width: w, height: 12)

        let logoWidth = min(0.66 * w, 560)
        logo.size = CGSize(width: logoWidth, height: logoWidth * 220 / 674)
        logo.position = CGPoint(x: w / 2, y: h - (isPad ? 0.14 : 0.10) * h - logo.size.height * 0.8)

        let roadRect = CGRect(x: 0.12 * w - 14, y: 42, width: 0.68 * w + 28, height: 32)
        road.path = CGPath(roundedRect: roadRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
        dashes.forEach { $0.removeFromParent() }
        dashes = stride(from: CGFloat(0), to: 0.68 * w, by: 26).map { x in
            let d = SKSpriteNode(color: Palette.paper, size: CGSize(width: 14, height: 3))
            d.anchorPoint = CGPoint(x: 0, y: 0.5)
            d.position = CGPoint(x: 0.12 * w + x, y: 58)
            d.zPosition = 2
            addChild(d)
            return d
        }

        stopSign.position = CGPoint(x: stopX + 30, y: 44)
        if phase == .loading {
            bunny.position = CGPoint(x: stopX + 62, y: 44)
            girl.position = CGPoint(x: stopX + 96, y: 44)
        }
        play.position = CGPoint(x: w / 2, y: (isPad ? 130 : 97) + 48)
        notes.forEach(placeNote)
        placeBus()
        updateHills()
    }

    /// The bus front follows the progress along the road; the door ends up at the stop.
    private func placeBus() {
        let w = size.width
        let left = 0.12 * w + 0.68 * w * progress
        bus.position = CGPoint(x: left - 0.78 * 120 + 60, y: 34 + 37.5)
        let length = 0.68 * w * progress
        for d in dashes {
            let x = d.position.x - 0.12 * w
            d.isHidden = x >= length
            d.size.width = clamp(length - x, 0, 14)
        }
    }

    private func updateHills() {
        for (i, layer) in hills.enumerated() {
            let offset = reduceMotion ? 0 : -positiveMod(elapsed * 1024 / layer.period, 1024)
            for (k, tile) in layer.tiles.enumerated() {
                tile.position = CGPoint(x: offset + CGFloat(k) * 1024, y: i == 1 ? -10 : 0)
            }
        }
    }

    // MARK: - Loading: real work, shown as the bus driving

    private func startLoading() {
        let scale = view?.contentScaleFactor ?? 2
        let chunkIndices = Array(-2...2)
        tasksTotal = 2 + chunkIndices.count

        // 1. All game textures into GPU memory.
        let names = Art.sizes.keys.filter { !$0.hasPrefix("splash") && $0 != "logo_happybus" }
        SKTexture.preload(names.map { Art.texture($0) }) { [weak self] in
            DispatchQueue.main.async { self?.tasksDone += 1 }
        }
        // 2. The audio engine and sound buffers.
        DispatchQueue.main.async { [weak self] in
            _ = Sound.shared
            _ = Music.shared
            self?.tasksDone += 1
        }
        // 3. The first road pieces, drawn in the background for the game scene.
        guard let tiles = RoadTiles() else { tasksDone += chunkIndices.count; return }
        let terrain = Terrain()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for i in chunkIndices {
                if let (image, size) = RoadChunk.renderSurface(index: i, terrain: terrain, tiles: tiles, scale: scale) {
                    SurfaceCache.shared.put(i, image, size, scale: scale)
                }
                DispatchQueue.main.async { self?.tasksDone += 1 }
            }
        }
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - lastTime))
        lastTime = currentTime
        elapsed += dt
        updateHills()

        guard phase == .loading else { return }
        // Waiting passengers wave: frames swap every 0.42 s, the two of them out of step.
        waveTimer += dt
        if waveTimer > 0.42 {
            waveTimer = 0
            waveFrame.toggle()
            bunny.texture = Art.texture(waveFrame ? "bunny_stand" : "bunny_wave")
            girl.texture = Art.texture(waveFrame ? "girl_wave" : "girl_stand")
        }

        // The bus never gets ahead of the real loading, and the drive takes at least 1.5 s.
        let loaded = CGFloat(tasksDone) / CGFloat(max(1, tasksTotal))
        let speed = 0.5 + 0.35 * abs(sin(elapsed / 0.7)) * CGFloat.random(in: 0...1)
        progress = min(progress + dt * speed, loaded, elapsed / Self.minDuration)
        placeBus()
        if progress >= 1 {
            phase = .arriving
            arrive()
        }
    }

    // MARK: - Arrival: doors open, passengers board, Play pops up

    private func arrive() {
        rig.removeAction(forKey: "rumble")
        wheels.forEach { $0.removeAction(forKey: "roll") }
        let doorTarget = stopX - 51
        let open = SKAction.run { [weak self] in
            guard let self else { return }
            Sound.shared.play("door", volume: 0.7)
            self.doorLeft.run(.moveTo(x: self.busLocal(150.5, 101).x - 7, duration: 0.4))
            self.doorRight.run(.moveTo(x: self.busLocal(170.5, 101).x + 7, duration: 0.4))
        }
        let close = SKAction.run { [weak self] in
            guard let self else { return }
            Sound.shared.play("door", volume: 0.6)
            self.doorLeft.run(.moveTo(x: self.busLocal(150.5, 101).x, duration: 0.4))
            self.doorRight.run(.moveTo(x: self.busLocal(170.5, 101).x, duration: 0.4))
        }
        func walk(_ p: SKSpriteNode, _ kind: String) -> SKAction {
            .run {
                p.texture = Art.texture(kind + "_stand")
                let m = SKAction.moveTo(x: doorTarget, duration: 1)
                m.timingMode = .easeIn
                p.run(m)
            }
        }
        func board(_ p: SKSpriteNode) -> SKAction {
            .run {
                p.run(.fadeOut(withDuration: 0.3))
                Sound.shared.play("ding", volume: 0.8)
            }
        }
        run(.sequence([
            .wait(forDuration: 0.3), open,
            .wait(forDuration: 0.4), walk(bunny, "bunny"),
            .wait(forDuration: 1.0), board(bunny), walk(girl, "girl"),
            .wait(forDuration: 1.0), board(girl),
            .wait(forDuration: 0.4), close,
            .run { [weak self] in self?.showPlay() },
        ]))
    }

    private func showPlay() {
        phase = .ready
        Sound.shared.play("pop")
        let up = SKAction.scale(to: 1.15, duration: 0.25)
        up.timingMode = .easeOut
        let settle = SKAction.scale(to: 1, duration: 0.2)
        settle.timingMode = .easeInEaseOut
        play.run(.sequence([up, settle, .run { [weak self] in
            if self?.autoplay == true { self?.run(.sequence([.wait(forDuration: 0.6), .run { self?.pressPlay() }])) }
        }]))
    }

    private func pressPlay() {
        guard phase == .ready else { return }
        phase = .arriving  // ignore further taps
        Sound.shared.play("horn")
        play.childNode(withName: "face")?.position.y = -6
        run(.sequence([.wait(forDuration: 0.15), .run { [weak self] in self?.onPlay?() }]))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard phase == .ready, let t = touches.first else { return }
        let p = t.location(in: self)
        if hypot(p.x - play.position.x, p.y - play.position.y) < 72 { pressPlay() }
    }
}
