import CoreImage
import SpriteKit
import UIKit

/// The island map (design: "Happy Bus: карта островов"). Four islands, ten round badges and a ring road.
/// Tap a badge: the bus drives there along the roads by the shortest way, then that place's level starts.
/// Tapping the badge the bus already stands on starts it at once.
/// The place the bus stands on is in the spotlight (design "Happy Bus: активная локация на карте", variant D):
/// its badge is bigger, sits on a yellow rim and breathes; the other badges are smaller and paler. No names.
final class MapScene: SKScene, SafeAreaScene {
    var safeInsets: UIEdgeInsets = .zero { didSet { layout() } }
    var onPick: ((Location) -> Void)?
    var onBack: (() -> Void)?

    private let map = Art.sprite("map_islands")
    /// Per place: the node that is moved and scaled, the badge picture and the yellow rim.
    private var badges: [String: SKNode] = [:]
    private var badgeSprites: [String: SKSpriteNode] = [:]
    private var rims: [String: SKNode] = [:]
    /// Pale copies of the badges for the places out of the spotlight.
    private var paleTextures: [String: SKTexture] = [:]
    private let bus = SKNode()
    /// The bus picked in the garage, drawn as its preview with passengers (as in the garage strip).
    private let busPicture = "bus_\(BusModel.current.id)_preview"
    private lazy var busSprite = Art.sprite(busPicture)
    private let back = SKNode()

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
            let node = SKNode()
            node.zPosition = 2
            let rim = SKNode()
            rim.zPosition = -1
            rim.isHidden = true
            node.addChild(rim)
            let b = Art.sprite(loc.badge)
            b.anchorPoint = CGPoint(x: 0.5, y: 1 - 0.472)
            node.addChild(b)
            addChild(node)
            badges[loc.id] = node
            badgeSprites[loc.id] = b
            rims[loc.id] = rim
            paleTextures[loc.id] = Self.pale(loc.badge)
        }

        busSprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        bus.addChild(busSprite)
        bus.zPosition = 5
        addChild(bus)

        buildBack()
        layout()
        spotlight(Location.named(at) != nil ? at : nil)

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
            badges[loc.id]?.position = point(loc.mapPos)
            badgeSprites[loc.id]?.size = CGSize(width: 100 * k, height: 106 * k)
            if let rim = rims[loc.id] { buildRim(rim) }
        }
        busSprite.size = CGSize(width: 62 * k, height: 62 * k * Art.size(busPicture).height / 320)
        if !moving { placeBus(at: MapRoads.position(at), resting: true) }
        let left = max(safeInsets.left, 12) + 34, top = size.height - max(safeInsets.top, 4) - 34
        back.position = CGPoint(x: left, y: top)
    }

    /// The yellow rim under the active badge: a disc 0.944 of the badge wide, centred 2.3 % of its height
    /// below the anchor, with a 3-point plum outline and a plum shadow 6 points lower.
    private func buildRim(_ rim: SKNode) {
        rim.removeAllChildren()
        let r = 47.2 * k
        let centre = CGPoint(x: 0, y: -0.023 * 106 * k)
        for (radius, dy, color) in [(r + 3 * k, -6 * k, Palette.plum), (r + 3 * k, 0, Palette.plum), (r, 0, Palette.yellow)] {
            let c = SKShapeNode(circleOfRadius: radius)
            c.position = CGPoint(x: centre.x, y: centre.y + dy)
            c.fillColor = color
            c.strokeColor = .clear
            rim.addChild(c)
        }
    }

    /// A badge with less colour and a little lighter, like CSS `saturate(.45) brightness(1.04)`.
    /// Worked out in sRGB so the colours match the design.
    private static func pale(_ name: String) -> SKTexture? {
        guard let cg = Art.cgImage(name), let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let image = CIImage(cgImage: cg)
        let grey = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.45])
        let k: CGFloat = 1.04
        let light = grey.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
        ])
        let context = CIContext(options: [.workingColorSpace: srgb, .outputColorSpace: srgb])
        guard let out = context.createCGImage(light, from: image.extent, format: .RGBA8, colorSpace: srgb) else { return nil }
        return SKTexture(cgImage: out)
    }

    /// Puts one place in the spotlight and the others in the shade.
    private func spotlight(_ id: String?) {
        for (key, node) in badges {
            let on = key == id
            node.removeAction(forKey: "breathe")
            rims[key]?.isHidden = !on
            if let loc = Location.named(key) {
                badgeSprites[key]?.texture = on ? Art.texture(loc.badge) : (paleTextures[key] ?? Art.texture(loc.badge))
            }
            node.zPosition = on ? 3 : 2
            let target: CGFloat = on ? 1.14 : 0.9
            node.run(.scale(to: target, duration: 0.2), withKey: "breathe")
            if on, !reduceMotion {
                let up = SKAction.scale(to: 1.2, duration: 0.8)
                let down = SKAction.scale(to: 1.14, duration: 0.8)
                up.timingMode = .easeInEaseOut
                down.timingMode = .easeInEaseOut
                node.run(.sequence([.scale(to: 1.14, duration: 0.2), .repeatForever(.sequence([up, down]))]),
                         withKey: "breathe")
            }
        }
    }

    private func placeBus(at p: CGPoint, resting: Bool) {
        // Standing at the depot the bus sits on its roof line; at a place it parks on the badge's top.
        let lift: CGFloat = (resting && at == MapRoads.depot) ? 6 : 30
        let q = point(CGPoint(x: p.x, y: p.y - lift))
        bus.position = CGPoint(x: q.x, y: q.y + hop * busSprite.size.height * 0.06)
    }

    // MARK: Back button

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
        badgeSprites[id]?.run(.sequence([.scale(to: 1.12, duration: 0.08), .scale(to: 1, duration: 0.12)]))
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
        spotlight(Location.named(at) != nil ? at : nil)
        Sound.shared.play("pop")
        if let loc = Location.named(at) { start(loc) }
    }
}
