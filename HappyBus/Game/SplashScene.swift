import SpriteKit
import UIKit

/// Loading scene shown right after the iOS launch screen (design "Happy Bus: варианты заставки и загрузки",
/// variant 4 "Остановка"). The New York bus waits at the stop with its doors open; with the real
/// loading progress five passengers hop in one by one, and a circle under the logo lights up for each.
/// When all are aboard the doors close, the riders show in the windows, and a Play button pops up
/// at the empty stop. Play: the bus honks and drives off to the garage. It stays at least 1.5 s.
///
/// Everything is laid out in the design's 844×390 frame (y down) inside `stage`, which stays centred,
/// so wider or narrower screens only show more or less sky, hills and road at the sides.
/// The iOS launch screen (built by Tools/build_assets.swift) is the same picture with the doors closed.
final class SplashScene: SKScene, SafeAreaScene {
    var safeInsets: UIEdgeInsets = .zero
    var onPlay: (() -> Void)?

    private enum Phase { case loading, closing, ready, leaving }
    private var phase = Phase.loading

    static let designWidth: CGFloat = 844
    static let busX: CGFloat = 120, busScale: CGFloat = 0.75
    static var busY: CGFloat { 352 - 187 * busScale }
    static let queueX: [CGFloat] = [446, 502, 558, 614, 670]
    static let queueKinds = ["girl", "bunny", "gran", "puppy", "boy"]
    static let paxSize = CGSize(width: 56 * 0.9, height: 86 * 0.9)

    private let stage = SKNode()
    private let busNode = SKNode()
    private let art = BusArt(BusModel.named("ny_retro")!, scale: busScale)
    private let riders = Art.sprite("bus_ny_retro_passengers_demo", scale: busScale)
    private var wheels: [SKSpriteNode] = []
    private var queue: [SKSpriteNode] = []
    private var counters: [SKShapeNode] = []
    private let play = SKNode()

    // Loading
    private var progress: CGFloat = 0
    private var tasksDone = 0
    private var tasksTotal = 1
    private var elapsed: CGFloat = 0
    private var lastTime: TimeInterval = 0
    private var boarded = 0       // passengers that have started their hop
    private var landed = 0        // passengers inside the bus
    private var lastHop: CGFloat = -1
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled
    private let autoplay = UserDefaults.standard.bool(forKey: "autoplay")
    private var isSetUp = false

    private static let minDuration: CGFloat = 1.5
    private static let hopTime: TimeInterval = 0.55

    /// A point of the design frame (x right, y down) in stage space.
    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: 390 - y) }

    /// A sprite placed by its top-left corner in the design frame.
    @discardableResult
    private func place(_ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, z: CGFloat) -> SKSpriteNode {
        let s = Art.sprite(name)
        s.size = CGSize(width: w, height: h)
        s.anchorPoint = CGPoint(x: 0, y: 1)
        s.position = pt(x, y)
        s.zPosition = z
        stage.addChild(s)
        return s
    }

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = Palette.sky
        addChild(stage)
        build()
        layout()
        startLoading()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if isSetUp { layout() }
    }

    private func layout() {
        stage.position = CGPoint(x: (size.width - Self.designWidth) / 2, y: 0)
        // Play stands where the queue was, by the stop.
        play.position = CGPoint(x: stage.position.x + 586, y: 390 - 290)
    }

    private func build() {
        let plum = Palette.plum
        // Sky: sun and clouds.
        place("sun_simple", 752, 22, 60, 60, z: -9)
        place("cloud_puffy", 30, 26, 118, 66, z: -9)
        place("cloud_small", 640, 96, 60, 43, z: -9)
        // Hills, repeated to the sides for wide screens.
        for dx in [CGFloat(-1024), 0, 1024] {
            place("bg2_far_hills", -90 + dx, 0, 1024, 390, z: -8)
            place("bg3_near_hills", -160 + dx, 14, 1024, 390, z: -7)
        }
        // Grass, road with dashes and the kerb, drawn far past both screen edges.
        let left: CGFloat = -1210, width: CGFloat = 844 + 2420
        let grass = SKSpriteNode(color: UIColor(hex: 0x7DCF5A), size: CGSize(width: width, height: 20))
        grass.anchorPoint = CGPoint(x: 0, y: 1)
        grass.position = pt(left, 372)
        grass.zPosition = -6
        stage.addChild(grass)
        let road = SKShapeNode(rect: CGRect(x: left, y: 390 - 352 - 38, width: width, height: 38))
        road.fillColor = UIColor(hex: 0x7A6E96)
        road.strokeColor = plum
        road.lineWidth = 4
        road.zPosition = -5
        stage.addChild(road)
        for x in stride(from: left + 12, to: left + width, by: 40) {
            let d = SKShapeNode(rect: CGRect(x: x, y: 390 - 352 - 21, width: 20, height: 4), cornerRadius: 2)
            d.fillColor = Palette.paper
            d.strokeColor = .clear
            d.zPosition = -4
            stage.addChild(d)
        }
        let kerb = SKShapeNode(rect: CGRect(x: left, y: 390 - 340 - 14, width: width, height: 14))
        kerb.fillColor = UIColor(hex: 0xE9E5F2)
        kerb.strokeColor = plum
        kerb.lineWidth = 3
        kerb.zPosition = -3
        stage.addChild(kerb)

        // Logo, 450 wide.
        place("logo_happybus", 422 - 225, 6, 450, 450 * 220 / 674, z: 5)

        // Seat counter: one circle per passenger.
        for i in 0..<5 {
            let c = SKShapeNode(circleOfRadius: 12)
            c.position = pt(342 + CGFloat(i) * 40, 160)
            c.fillColor = Palette.paper
            c.strokeColor = plum
            c.lineWidth = 3.5
            c.zPosition = 6
            stage.addChild(c)
            counters.append(c)
        }

        buildBus()
        place("stop_sign", 372, 214, 46, 128, z: 12)

        let h = Self.paxSize.height
        for (i, kind) in Self.queueKinds.enumerated() {
            let p = place(kind + "_stand", Self.queueX[i], 344 - h, Self.paxSize.width, h, z: 14)
            p.userData = ["y": p.position.y]
            queue.append(p)
        }
        buildPlay()
    }

    private func buildBus() {
        let s = Self.busScale
        // The BusArt node sits at the design point (160, 100) of the bus.
        busNode.position = pt(Self.busX + 160 * s, Self.busY + 100 * s)
        busNode.zPosition = 10
        stage.addChild(busNode)
        busNode.addChild(art.node)
        riders.position = art.local(160, 100)
        riders.zPosition = 0.5
        riders.alpha = 0
        art.node.addChild(riders)
        art.setDoor(1)
        for c in art.wheelCenters {
            let w = Art.sprite("bus_ny_retro_wheel", scale: s)
            w.position = c
            w.zPosition = 4
            busNode.addChild(w)
            wheels.append(w)
        }
    }

    private func buildPlay() {
        let r: CGFloat = 44
        let shadow = SKShapeNode(circleOfRadius: r)
        shadow.position.y = -7
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        play.addChild(shadow)
        let face = SKShapeNode(circleOfRadius: r)
        face.name = "face"
        face.fillColor = Palette.coral
        face.strokeColor = Palette.plum
        face.lineWidth = 4.5
        face.zPosition = 1
        let tri = UIBezierPath()
        tri.move(to: CGPoint(x: -8, y: 13))
        tri.addLine(to: CGPoint(x: 13, y: 0))
        tri.addLine(to: CGPoint(x: -8, y: -13))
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

    // MARK: - Loading: real work, shown as passengers getting on

    private func startLoading() {
        let scale = view?.contentScaleFactor ?? 2
        let chunkIndices = SurfaceCache.firstChunks
        tasksTotal = 2 + chunkIndices.count

        // 1. All game textures into GPU memory.
        let names = Art.sizes.keys.filter { $0 != "logo_happybus" }
        SKTexture.preload(names.map { Art.texture($0) }) { [weak self] in
            DispatchQueue.main.async { self?.tasksDone += 1 }
        }
        // 2. The audio engine and sound buffers.
        DispatchQueue.main.async { [weak self] in
            _ = Sound.shared
            _ = Music.shared
            self?.tasksDone += 1
        }
        // 3. The first road pieces of the last place played, drawn in the background for the game scene.
        SurfaceCache.shared.prerender(.current, scale: scale) { [weak self] in self?.tasksDone += 1 }
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - lastTime))
        lastTime = currentTime
        elapsed += dt
        guard phase == .loading else { return }

        // Waiting passengers bounce on the spot, out of step.
        if !reduceMotion {
            for (i, p) in queue.enumerated() where i >= boarded {
                let y = p.userData?["y"] as? CGFloat ?? 0
                p.position.y = y + abs(sin(elapsed * 5 + CGFloat(i))) * 4
            }
        }

        // Progress never gets ahead of the real loading, and it takes at least 1.5 s.
        let loaded = CGFloat(tasksDone) / CGFloat(max(1, tasksTotal))
        progress = min(loaded, elapsed / Self.minDuration)
        // Passenger i gets on once another fifth is loaded, at most one hop every 0.25 s.
        if boarded < 5, progress >= CGFloat(boarded + 1) / 5 - 0.001, elapsed - lastHop >= 0.25 {
            hop(boarded)
            boarded += 1
            lastHop = elapsed
        }
    }

    /// A passenger jumps from the queue into the open door; a circle lights up when they are in.
    private func hop(_ i: Int) {
        let p = queue[i]
        p.position.y = p.userData?["y"] as? CGFloat ?? p.position.y
        let doorX = Self.busX + 160 * Self.busScale
        let t = Self.hopTime
        let across = SKAction.moveTo(x: doorX - 22, duration: t)
        across.timingMode = .easeInEaseOut
        let up = SKAction.moveBy(x: 0, y: 46, duration: t / 2)
        up.timingMode = .easeOut
        let down = SKAction.moveBy(x: 0, y: -46, duration: t / 2)
        down.timingMode = .easeIn
        p.run(.sequence([
            .group([across, .sequence([up, down]), .sequence([.wait(forDuration: t * 0.8), .fadeOut(withDuration: t * 0.2)])]),
            .run { [weak self] in self?.didBoard(i) },
        ]))
        Sound.shared.play("boing", volume: 0.5)
    }

    private func didBoard(_ i: Int) {
        Sound.shared.play("ding", volume: 0.8)
        let c = counters[i]
        c.fillColor = Palette.yellow
        c.run(.sequence([.scale(to: 1.25, duration: 0.1), .scale(to: 13.0 / 12, duration: 0.12)]))
        landed += 1
        if landed == 5 { closeDoors() }
    }

    // MARK: - All aboard: doors close, riders show, Play pops up

    private func closeDoors() {
        phase = .closing
        let t: TimeInterval = 0.7
        run(.sequence([
            .wait(forDuration: 0.2),
            .run { [weak self] in
                guard let self else { return }
                Sound.shared.play("door", volume: 0.7)
                self.riders.run(.fadeIn(withDuration: t))
                let art = self.art
                art.node.run(.customAction(withDuration: t) { _, e in art.setDoor(1 - e / CGFloat(t)) })
            },
            .wait(forDuration: t + 0.15),
            .run { [weak self] in self?.showPlay() },
        ]))
    }

    private func showPlay() {
        phase = .ready
        for (i, c) in counters.enumerated() {
            let a = SKAction.scale(to: 0, duration: 0.18)
            a.timingMode = .easeIn
            c.run(.sequence([.wait(forDuration: 0.04 * Double(i)), a]))
        }
        Sound.shared.play("pop")
        let up = SKAction.scale(to: 1.15, duration: 0.25)
        up.timingMode = .easeOut
        let settle = SKAction.scale(to: 1, duration: 0.2)
        settle.timingMode = .easeInEaseOut
        play.run(.sequence([.wait(forDuration: 0.2), up, settle, .run { [weak self] in
            if self?.autoplay == true { self?.run(.sequence([.wait(forDuration: 0.6), .run { self?.pressPlay() }])) }
        }]))
    }

    /// Play: the bus honks and drives off to the right, then the garage opens.
    private func pressPlay() {
        guard phase == .ready else { return }
        phase = .leaving
        Sound.shared.play("horn")
        play.childNode(withName: "face")?.position.y = -5
        play.run(.sequence([.wait(forDuration: 0.12), .scale(to: 0, duration: 0.18)]))
        let squash = SKAction.sequence([.scaleX(to: 1.03, y: 0.95, duration: 0.1), .scale(to: 1, duration: 0.12)])
        let drive = SKAction.moveBy(x: 1000, y: 0, duration: 1.1)
        drive.timingMode = .easeIn
        let spin = SKAction.repeatForever(.rotate(byAngle: -2 * .pi, duration: 0.35))
        wheels.forEach { $0.run(.sequence([.wait(forDuration: 0.25), spin])) }
        busNode.run(.sequence([squash, .wait(forDuration: 0.05), drive]))
        run(.sequence([.wait(forDuration: 1.0), .run { [weak self] in self?.onPlay?() }]))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard phase == .ready, let t = touches.first else { return }
        let p = t.location(in: self)
        if hypot(p.x - play.position.x, p.y - play.position.y) < 64 { pressPlay() }
    }
}
