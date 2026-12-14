import SpriteKit

/// The player's bus: a chassis body and two wheel bodies joined by pins (SKPhysicsJointPin).
/// Its picture is one of the garage buses (BusModel), built from layers by BusArt.
/// Art coordinates are the 320-wide design space (y down); in game the bus is scaled by 0.6.
final class Bus {
    static let s = Tuning.busScale
    static let wheelRadius: CGFloat = 29 * s

    /// Wheel centres relative to the chassis: the same on every bus.
    static let wheelAnchors = [CGPoint(x: (82 - 160) * s, y: -60 * s), CGPoint(x: (244 - 160) * s, y: -60 * s)]
    /// Chassis centre above the road line when the bus stands on flat road.
    static let rideHeight: CGFloat = -4 + wheelRadius + 60 * s

    let model: BusModel
    let chassis = SKNode()
    let wheels: [SKSpriteNode]
    private let art: BusArt
    private var visual: SKNode { art.node }
    private var seats: [SKSpriteNode] { art.seats }
    private var seatKinds: [String?]
    private var seatPop: [CGFloat]
    private var nextSeat = 0

    private(set) var doorOpen: CGFloat = 0
    var doorTarget: CGFloat = 0
    private var bob: CGFloat = 0
    private var bobVelocity: CGFloat = 0
    /// Horn: sound waves in front of the bus for half a second.
    private var hornTime: CGFloat = 0
    private var hornWaves: [SKShapeNode] = []
    private var lastVy: CGFloat = 0
    private weak var world: SKNode?

    var body: SKPhysicsBody { chassis.physicsBody! }
    var velocity: CGVector { body.velocity }

    private func local(_ x: CGFloat, _ y: CGFloat) -> CGPoint { art.local(x, y) }

    init(model: BusModel = .current) {
        self.model = model
        art = BusArt(model, scale: Self.s)
        seatKinds = Array(repeating: nil, count: art.seats.count)
        seatPop = Array(repeating: 0, count: art.seats.count)
        chassis.zPosition = Z.bus
        // The same box on every bus (taller buses only grow upwards), so they all drive alike.
        let pb = SKPhysicsBody(rectangleOf: CGSize(width: 292 * Self.s, height: 124 * Self.s),
                               center: CGPoint(x: 6 * Self.s, y: 12 * Self.s))
        pb.density = 1
        pb.friction = 0.6
        pb.restitution = 0
        pb.linearDamping = 0.1
        pb.angularDamping = 0.6
        pb.categoryBitMask = PhysicsCategory.chassis
        pb.collisionBitMask = PhysicsCategory.road
        pb.contactTestBitMask = 0
        chassis.physicsBody = pb

        // The picture rides in `visual`, which springs a little relative to the wheels (visual suspension).
        chassis.addChild(art.node)

        wheels = Self.wheelAnchors.map { _ in
            let w = Art.sprite(model.wheel, scale: Self.s)
            w.zPosition = Z.wheels
            let b = SKPhysicsBody(circleOfRadius: Self.wheelRadius)
            b.density = 3
            b.friction = 1
            b.restitution = 0.05
            b.angularDamping = 0
            b.linearDamping = 0.05
            b.categoryBitMask = PhysicsCategory.wheel
            b.collisionBitMask = PhysicsCategory.road
            b.contactTestBitMask = 0
            w.physicsBody = b
            return w
        }
    }

    /// Adds the bus to the world standing on the road at x, and pins the wheels to the chassis.
    func spawn(in world: SKNode, physics: SKPhysicsWorld, x: CGFloat, terrain: Terrain) {
        self.world = world
        chassis.position = CGPoint(x: x, y: terrain.height(x) + Self.rideHeight)
        chassis.zRotation = 0
        world.addChild(chassis)
        for (wheel, anchor) in zip(wheels, Self.wheelAnchors) {
            wheel.position = CGPoint(x: chassis.position.x + anchor.x, y: chassis.position.y + anchor.y)
            world.addChild(wheel)
            physics.add(SKPhysicsJointPin.joint(withBodyA: body, bodyB: wheel.physicsBody!, anchor: wheel.position))
        }
    }

    /// Puts the bus back on its wheels at x, a little above the road, with a hop.
    func recover(at x: CGFloat, terrain: Terrain) {
        let angle = terrain.slope(x)
        chassis.zRotation = angle
        chassis.position = CGPoint(x: x, y: terrain.height(x) + Self.rideHeight + 30)
        body.velocity = CGVector(dx: 0, dy: 160)
        body.angularVelocity = 0
        for (wheel, anchor) in zip(wheels, Self.wheelAnchors) {
            let p = anchor.applying(CGAffineTransform(rotationAngle: angle))
            wheel.position = CGPoint(x: chassis.position.x + p.x, y: chassis.position.y + p.y)
            wheel.physicsBody?.velocity = CGVector(dx: 0, dy: 160)
            wheel.physicsBody?.angularVelocity = 0
        }
        visual.run(.sequence([.scaleX(to: 1.1, y: 0.85, duration: 0.1),
                              .scaleX(to: 0.95, y: 1.1, duration: 0.12),
                              .scale(to: 1, duration: 0.12)]))
    }

    /// Spins both wheels so the bus rolls at `speed` points per second (positive = forward/right).
    func setWheelSpeed(_ speed: CGFloat) {
        for w in wheels { w.physicsBody?.angularVelocity = -speed / Self.wheelRadius }
    }

    /// World x of the front bumper.
    var frontX: CGFloat {
        guard let world else { return chassis.position.x }
        return chassis.convert(local(310, 150 + model.lift), to: world).x
    }

    /// World x of the rear wheel's centre.
    var rearWheelX: CGFloat { wheels[0].position.x }

    /// World x of the middle of the door.
    var doorX: CGFloat {
        guard let world else { return chassis.position.x }
        return chassis.convert(local(160.5, 150 + model.lift), to: world).x
    }

    /// True if a world point lies inside the bus body (for collecting notes).
    func contains(worldPoint p: CGPoint) -> Bool {
        guard let world else { return false }
        let l = chassis.convert(p, from: world)
        return abs(l.x) < 100 && l.y > -60 && l.y < 72 + model.lift * Self.s
    }

    /// A passenger appears in the next window; when all of them are full the oldest seat is reused.
    func seat(_ kind: String) {
        let j = nextSeat % seats.count
        nextSeat += 1
        seats[j].texture = Art.texture(kind + "_seat")
        seats[j].isHidden = false
        seatKinds[j] = kind
        seatPop[j] = 1
    }

    /// The passenger leaves their window (if they have one).
    func unseat(_ kind: String) {
        guard let j = seatKinds.lastIndex(of: kind) else { return }
        seatKinds[j] = nil
        seats[j].isHidden = true
        seatPop[j] = 1
    }

    /// Shows a passenger in the door opening. `u` goes 0 → 1 while climbing in (1 → 0 while climbing out):
    /// first they step up, then wave in the doorway, then go inside.
    func showInDoor(_ kind: String, u: CGFloat, time: CGFloat) {
        let climb = min(1, u / 0.2), inside = max(0, (u - 0.75) / 0.25)
        let waving = u > 0.2 && u < 0.75 && sin(time * 8) > -0.2
        art.doorPerson.texture = Art.texture(kind + (waving ? "_wave" : "_stand"))
        art.doorPerson.alpha = 1 - inside
        let dy = model.doorCenter.y - 99
        let centre = local(128.5 + inside * 10 + 31.5, 62.4 + (1 - climb) * 29 + 48.5 + dy)
        art.doorPerson.position = CGPoint(x: centre.x - art.doorCrop.position.x, y: centre.y - art.doorCrop.position.y)
        art.doorCrop.isHidden = false
    }

    func hideInDoor() {
        art.doorCrop.isHidden = true
    }

    func honk() {
        hornTime = 0.5
        bobVelocity += 60  // a little hop, as in the design
        if hornWaves.isEmpty {
            hornWaves = (0..<3).map { _ in
                let w = SKShapeNode()
                w.strokeColor = Palette.plum
                w.lineWidth = 7 * Self.s
                w.lineCap = .round
                w.position = local(312, 96 + model.lift)
                w.zPosition = 4
                visual.addChild(w)
                return w
            }
        }
        visual.removeAction(forKey: "honk")
        visual.run(.sequence([.scaleX(to: 1.04, y: 0.96, duration: 0.07),
                              .scaleX(to: 0.98, y: 1.03, duration: 0.09),
                              .scale(to: 1, duration: 0.08)]), withKey: "honk")
    }

    func update(dt: CGFloat, time: CGFloat) {
        if hornTime > 0 || hornWaves.contains(where: { !$0.isHidden }) {
            hornTime = max(0, hornTime - dt)
            for (i, w) in hornWaves.enumerated() {
                w.isHidden = hornTime <= 0
                guard hornTime > 0 else { continue }
                let r = (16 + CGFloat(i) * 16 + (0.5 - hornTime) * 30) * Self.s
                w.path = UIBezierPath(arcCenter: .zero, radius: r, startAngle: -0.7, endAngle: 0.7, clockwise: true).cgPath
                w.alpha = min(1, hornTime * 4)
            }
        }
        doorOpen += (doorTarget - doorOpen) * min(1, dt * 6)
        art.setDoor(doorOpen)

        // Visual suspension: the body springs against bumps (vertical acceleration of the chassis).
        let vy = body.velocity.dy
        let ay = (vy - lastVy) / max(dt, 0.001)
        lastVy = vy
        bobVelocity += (-160 * bob - 9 * bobVelocity + clamp(ay, -3000, 3000) * 0.012) * dt
        bob = clamp(bob + bobVelocity * dt, -6, 6)
        visual.position.y = bob * Self.s

        // Passengers sway on bumps and pop up when they take a seat.
        let speed = abs(body.velocity.dx)
        for j in seats.indices {
            seatPop[j] = max(0, seatPop[j] - dt * 2.5)
            let jig = sin(time * 9 + CGFloat(j) * 1.7) * min(1.5, speed / 120) + bob * 0.4
            let pop = 8 * seatPop[j] * sin(seatPop[j] * .pi)
            seats[j].position = CGPoint(x: 0, y: art.seatBase(j) + (pop - jig) * Self.s)
        }
        if model.driverCrop != nil { art.driver.position.y = -bob * 0.4 * Self.s }
    }
}
