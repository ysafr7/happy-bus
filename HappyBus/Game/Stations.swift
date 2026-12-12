import SpriteKit

/// The start station: building with canopy, traffic light, barrier and the start line.
/// The bus waits under the canopy; the light goes red → yellow → green and the barrier lifts.
final class StartGate {
    enum Light: String { case red, yellow, green }

    private let light: SKSpriteNode
    private let arm = Art.sprite("barrier_arm")

    init(in world: SKNode, terrain: Terrain) {
        let x = Level.startX
        let h = terrain.height(x)

        let station = Art.sprite(Location.current.stationStart)
        station.anchorPoint = .zero
        station.position = CGPoint(x: x, y: h + 6)
        station.zPosition = Z.stops
        world.addChild(station)

        light = Art.sprite("traffic_light_red")
        light.anchorPoint = .zero
        light.position = CGPoint(x: Level.lightX, y: h + 8)
        light.zPosition = Z.props
        world.addChild(light)

        let post = Art.sprite("barrier_post")
        post.anchorPoint = .zero
        post.position = CGPoint(x: Level.barrierX, y: h + 8)
        post.zPosition = Z.props
        world.addChild(post)

        // The arm pivots near its left end, on top of the post, in front of the bus.
        arm.anchorPoint = CGPoint(x: 7.0 / 150.0, y: 0.5)
        arm.position = CGPoint(x: Level.barrierX + 16, y: h + 8 + 72 - 22)
        arm.zPosition = Z.wheels + 2
        world.addChild(arm)

        let line = Art.sprite("start_line")
        line.position = CGPoint(x: Level.startLineX + 8, y: terrain.height(Level.startLineX))
        line.zPosition = Z.props
        world.addChild(line)
    }

    func setLight(_ l: Light) {
        light.texture = Art.texture("traffic_light_" + l.rawValue)
    }

    /// 0 = closed (horizontal), 1 = fully up (80°).
    func setLift(_ lift: CGFloat) {
        arm.zRotation = 80 * .pi / 180 * smoothstep(lift)
    }
}

/// The finish station with the chequered arch and the ribbon the bus breaks.
final class FinishGate {
    private let ribbon = Art.sprite("finish_ribbon")
    private let tornLeft = Art.sprite("finish_ribbon_left")
    private let tornRight = Art.sprite("finish_ribbon_right")
    private(set) var isTorn = false
    let groundY: CGFloat

    init(in world: SKNode, terrain: Terrain) {
        groundY = terrain.height(Level.finishX)

        let station = Art.sprite(Location.current.stationFinish)
        station.anchorPoint = .zero
        station.position = CGPoint(x: Level.finishX, y: groundY + 6)
        station.zPosition = Z.stops
        world.addChild(station)

        let line = Art.sprite("start_line")
        line.position = CGPoint(x: Level.ribbonX + 8, y: groundY)
        line.zPosition = Z.props
        world.addChild(line)

        ribbon.anchorPoint = .zero
        ribbon.position = CGPoint(x: Level.ribbonX, y: groundY + 40)
        ribbon.zPosition = Z.wheels + 2
        world.addChild(ribbon)

        tornLeft.anchorPoint = .zero
        tornLeft.position = CGPoint(x: Level.ribbonX, y: groundY + 12)
        tornRight.anchorPoint = .zero
        tornRight.position = CGPoint(x: Level.archRight - Level.pillar - 50, y: groundY + 12)
        for t in [tornLeft, tornRight] {
            t.zPosition = Z.stops + 1
            t.isHidden = true
            world.addChild(t)
        }
    }

    func tear() {
        guard !isTorn else { return }
        isTorn = true
        ribbon.isHidden = true
        tornLeft.isHidden = false
        tornRight.isHidden = false
    }

    /// Top of the arch centre and the two pillar tops, for confetti.
    var archCentre: CGPoint { CGPoint(x: (Level.archLeft + Level.archRight) / 2, y: groundY + 190) }
    var pillarTops: [CGPoint] {
        [CGPoint(x: Level.archLeft + Level.pillar / 2, y: groundY + 160),
         CGPoint(x: Level.archRight - Level.pillar / 2, y: groundY + 160)]
    }
}

/// Confetti pieces (6 shapes) that burst up, flutter and fall.
final class Confetti {
    private struct Piece {
        let node: SKSpriteNode
        var vx: CGFloat, vy: CGFloat, spin: CGFloat, phase: CGFloat, life: CGFloat
    }

    private static let kinds = ["confetti_rect", "confetti_circle", "confetti_tri",
                                "confetti_star", "confetti_curl", "confetti_note"]
    private var pieces: [Piece] = []
    private weak var world: SKNode?

    init(world: SKNode) { self.world = world }

    func burst(at p: CGPoint, count: Int) {
        guard let world else { return }
        for i in 0..<count {
            let a = CGFloat.pi / 2 + CGFloat.random(in: -1.1...1.1)
            let speed = CGFloat.random(in: 180...440)
            let n = Art.sprite(Self.kinds[i % Self.kinds.count], scale: CGFloat.random(in: 0.9...1.7))
            n.position = p
            n.zRotation = CGFloat.random(in: 0...6)
            n.zPosition = Z.wheels + 3
            world.addChild(n)
            pieces.append(Piece(node: n, vx: cos(a) * speed, vy: sin(a) * speed,
                                spin: CGFloat.random(in: -5...5), phase: CGFloat.random(in: 0...6),
                                life: CGFloat.random(in: 3...4.5)))
        }
    }

    func update(dt: CGFloat, time: CGFloat) {
        for i in pieces.indices {
            var p = pieces[i]
            p.vy -= 420 * dt
            p.vx *= 0.985
            p.vy = max(p.vy, -(90 + sin(time * 4 + p.phase) * 20))  // flutter down slowly
            p.node.position.x += p.vx * dt + sin(time * 3 + p.phase) * 20 * dt
            p.node.position.y += p.vy * dt
            p.node.zRotation += p.spin * dt
            p.life -= dt
            p.node.alpha = min(1, p.life)
            pieces[i] = p
        }
        for p in pieces where p.life <= 0 { p.node.removeFromParent() }
        pieces.removeAll { $0.life <= 0 }
    }
}
