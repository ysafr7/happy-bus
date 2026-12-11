import SpriteKit
import UIKit

/// The island map (design: "Happy Bus: карта островов"). Four islands, ten round badges and a ring road.
/// Tap a badge: the bus drives there along the roads by the shortest way, then that place's level starts.
/// Tapping the badge the bus already stands on starts it at once.
final class MapScene: SKScene, SafeAreaScene {
    var safeInsets: UIEdgeInsets = .zero { didSet { layout() } }
    var onPick: ((Location) -> Void)?
    var onBack: (() -> Void)?

    private let map = Art.sprite("map_islands")
    private var badges: [String: SKSpriteNode] = [:]
    private let ring = SKShapeNode()
    private let bus = SKNode()
    private let busSprite = Art.sprite("map_bus")
    private let back = SKNode()
    private let title = SKNode()
    private let titleLabel = SKLabelNode()
    private let titlePill = SKShapeNode()

    /// Where the bus stands: "depot" or a place id. Remembered between launches.
    private var at = UserDefaults.standard.string(forKey: "mapAt") ?? MapRoads.depot
    /// Map scale: the design is 844 × 390 points.
    private var k: CGFloat = 1
    private var path: [String] = []
    private var leg = 0
    private var legTime: CGFloat = 0
    private var moving = false
    private var picked = false
    private var lastTime: TimeInterval = 0
    private var hop: CGFloat = 0
    private var isSetUp = false
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled

    static let busSpeed: CGFloat = 260

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = UIColor(hex: 0x8FD3F4)
        map.zPosition = 0
        addChild(map)

        for loc in Location.all {
            let b = Art.sprite(loc.badge)
            b.anchorPoint = CGPoint(x: 0.5, y: 1 - 0.472)
            b.zPosition = 2
            addChild(b)
            badges[loc.id] = b
        }

        ring.strokeColor = Palette.coral
        ring.lineWidth = 4
        ring.zPosition = 1.5
        addChild(ring)

        busSprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        bus.addChild(busSprite)
        bus.zPosition = 5
        addChild(bus)

        buildBack()
        buildTitle()
        layout()
        if at != MapRoads.depot, let loc = Location.named(at) { showTitle(loc.name, animated: false) }

        // Debug aid: `-autoloc london` drives to a place on its own.
        if let id = UserDefaults.standard.string(forKey: "autoloc"), Location.named(id) != nil {
            run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in self?.pick(id) }]))
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layout()
    }

    // MARK: Layout

    /// Design point (844 × 390, y down) to scene point.
    private func point(_ p: CGPoint) -> CGPoint {
        CGPoint(x: size.width / 2 + (p.x - 422) * k, y: size.height / 2 + (195 - p.y) * k)
    }

    private func layout() {
        guard isSetUp else { return }
        k = min(size.width / 844, size.height / 390)
        map.position = CGPoint(x: size.width / 2, y: size.height / 2)
        map.size = CGSize(width: 844 * k, height: 390 * k)
        for loc in Location.all {
            guard let b = badges[loc.id] else { continue }
            b.position = point(loc.mapPos)
            b.size = CGSize(width: 100 * k, height: 106 * k)
        }
        let dash = CGPath(ellipseIn: CGRect(x: -56 * k, y: -56 * k, width: 112 * k, height: 112 * k), transform: nil)
        ring.path = dash.copy(dashingWithPhase: 0, lengths: [12 * k, 9 * k])
        busSprite.size = CGSize(width: 62 * k, height: 62 * k * 200 / 320)
        if !moving { placeBus(at: MapRoads.position(at), resting: true) }
        updateRing()
        let left = max(safeInsets.left, 12) + 34, top = size.height - max(safeInsets.top, 4) - 34
        back.position = CGPoint(x: left, y: top)
        title.position = CGPoint(x: size.width / 2, y: top)
    }

    private func placeBus(at p: CGPoint, resting: Bool) {
        // Standing at the depot the bus sits on its roof line; at a place it parks on the badge's top.
        let lift: CGFloat = (resting && at == MapRoads.depot) ? 6 : 30
        let q = point(CGPoint(x: p.x, y: p.y - lift))
        bus.position = CGPoint(x: q.x, y: q.y + hop * busSprite.size.height * 0.06)
    }

    private func updateRing() {
        if let b = badges[at] {
            ring.isHidden = false
            ring.position = b.position
            if ring.action(forKey: "spin") == nil, !reduceMotion {
                ring.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 6)), withKey: "spin")
            }
        } else {
            ring.isHidden = true
        }
    }

    // MARK: Buttons and title

    private func buildBack() {
        let r: CGFloat = 24
        let shadow = SKShapeNode(circleOfRadius: r)
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        shadow.position.y = -4
        let circle = SKShapeNode(circleOfRadius: r)
        circle.fillColor = Palette.paper
        circle.strokeColor = Palette.plum
        circle.lineWidth = 4
        let chevron = CGMutablePath()
        chevron.addLines(between: [CGPoint(x: 5, y: 10), CGPoint(x: -5, y: 0), CGPoint(x: 5, y: -10)])
        let arrow = SKShapeNode(path: chevron)
        arrow.strokeColor = Palette.plum
        arrow.lineWidth = 5
        arrow.lineCap = .round
        arrow.lineJoin = .round
        for n in [shadow, circle, arrow] { back.addChild(n) }
        back.zPosition = 10
        addChild(back)
    }

    private func buildTitle() {
        titlePill.fillColor = Palette.paper
        titlePill.strokeColor = Palette.plum
        titlePill.lineWidth = 3
        title.addChild(titlePill)
        titleLabel.fontName = HUD.roundedFontName
        titleLabel.fontSize = 22
        titleLabel.fontColor = Palette.plum
        titleLabel.verticalAlignmentMode = .center
        titleLabel.zPosition = 1
        title.addChild(titleLabel)
        title.zPosition = 10
        title.alpha = 0
        addChild(title)
    }

    private func showTitle(_ text: String, animated: Bool) {
        titleLabel.text = text
        let w = titleLabel.frame.width + 40
        titlePill.path = CGPath(roundedRect: CGRect(x: -w / 2, y: -19, width: w, height: 38),
                                cornerWidth: 19, cornerHeight: 19, transform: nil)
        title.removeAllActions()
        guard animated else { title.alpha = 1; return }
        title.alpha = 1
        title.setScale(0.6)
        title.run(.scale(to: 1, duration: 0.18))
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, !picked else { return }
        let p = t.location(in: self)
        if hypot(p.x - back.position.x, p.y - back.position.y) < 34 {
            Sound.shared.play("pop", volume: 0.7)
            onBack?()
            return
        }
        guard !moving else { return }
        let hit = Location.all.min { a, b in
            hypot(point(a.mapPos).x - p.x, point(a.mapPos).y - p.y) < hypot(point(b.mapPos).x - p.x, point(b.mapPos).y - p.y)
        }
        guard let loc = hit, hypot(point(loc.mapPos).x - p.x, point(loc.mapPos).y - p.y) < 52 * k else { return }
        pick(loc.id)
    }

    private func pick(_ id: String) {
        guard let loc = Location.named(id), !moving, !picked else { return }
        if let b = badges[id] {
            b.run(.sequence([.scale(to: 1.12, duration: 0.08), .scale(to: 1, duration: 0.12)]))
        }
        showTitle(loc.name, animated: true)
        SurfaceCache.shared.prerender(loc, scale: view?.contentScaleFactor ?? 2)
        if id == at {
            start(loc)
            return
        }
        Sound.shared.play("horn", volume: 0.8)
        path = MapRoads.route(from: at, to: id)
        leg = 0
        legTime = 0
        moving = true
        ring.isHidden = true
    }

    private func start(_ loc: Location) {
        picked = true
        Sound.shared.play("ding")
        run(.sequence([.wait(forDuration: 0.6), .run { [weak self] in self?.onPick?(loc) }]))
    }

    // MARK: Driving on the map

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 0 : CGFloat(min(currentTime - lastTime, 1.0 / 20))
        lastTime = currentTime
        guard moving, leg < path.count - 1 else { return }
        let a = MapRoads.position(path[leg]), b = MapRoads.position(path[leg + 1])
        let length = hypot(b.x - a.x, b.y - a.y)
        let duration = reduceMotion ? 0.3 : max(0.05, length / Self.busSpeed)
        legTime += dt
        let u = min(1, legTime / duration)
        if b.x != a.x { busSprite.xScale = b.x < a.x ? -1 : 1 }
        hop = reduceMotion ? 0 : abs(sin(CGFloat(currentTime) * .pi / 0.35))
        placeBus(at: CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u), resting: false)
        guard u >= 1 else { return }
        leg += 1
        legTime = 0
        if leg >= path.count - 1 { arrive() }
    }

    private func arrive() {
        moving = false
        hop = 0
        at = path.last ?? at
        UserDefaults.standard.set(at, forKey: "mapAt")
        placeBus(at: MapRoads.position(at), resting: true)
        updateRing()
        Sound.shared.play("pop")
        if let loc = Location.named(at) { start(loc) }
    }
}
