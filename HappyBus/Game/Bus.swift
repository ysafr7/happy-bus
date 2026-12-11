import SpriteKit

/// The yellow bus: a chassis body and two wheel bodies joined by pins (SKPhysicsJointPin).
/// Art coordinates are the 320×200 design space (y down); in game the bus is scaled by 0.6.
final class Bus {
    static let s = Tuning.busScale
    static let wheelRadius: CGFloat = 29 * s

    /// Converts a point of the 320×200 design space into chassis-local scene points.
    static func local(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: (x - 160) * s, y: (100 - y) * s)
    }

    static let wheelAnchors = [local(82, 160), local(244, 160)]
    /// Chassis centre above the road line when the bus stands on flat road.
    static let rideHeight: CGFloat = -4 + wheelRadius + 60 * s
    private static let windows: [CGPoint] = [CGPoint(x: 30, y: 46), CGPoint(x: 84, y: 46), CGPoint(x: 190, y: 46)]

    let chassis = SKNode()
    let wheels: [SKSpriteNode]
    private let visual = SKNode()
    private let doorLeft = Art.sprite("door_left_yellow", scale: s)
    private let doorRight = Art.sprite("door_right_yellow", scale: s)
    private let doorLeftHome = local(150.5, 101)
    private let doorRightHome = local(170.5, 101)
    private var seats: [SKSpriteNode] = []
    private var seatKinds: [String?] = [nil, nil, nil]
    private let doorCrop = SKCropNode()
    private let doorPerson = SKSpriteNode()
    private var seatPop: [CGFloat] = [0, 0, 0]
    private var nextSeat = 0
    private let driver = Art.sprite("driver", scale: s)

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

    init() {
        chassis.zPosition = Z.bus
        let pb = SKPhysicsBody(rectangleOf: CGSize(width: 292 * Self.s, height: 124 * Self.s), center: Self.local(166, 88))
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
        chassis.addChild(visual)
        visual.addChild(Art.sprite("body_yellow", scale: Self.s))

        for w in Self.windows {
            let crop = SKCropNode()
            crop.position = Self.local(w.x + 24, w.y + 26)
            crop.zPosition = 1
            let size = CGSize(width: 48 * Self.s, height: 52 * Self.s)
            crop.maskNode = SKSpriteNode(color: .white, size: size)
            let seat = SKSpriteNode(color: .clear, size: size)
            seat.isHidden = true
            crop.addChild(seat)
            visual.addChild(crop)
            seats.append(seat)
        }

        let driverCrop = SKCropNode()
        driverCrop.position = Self.local(276, 72)
        driverCrop.zPosition = 1
        driverCrop.maskNode = SKSpriteNode(color: .white, size: CGSize(width: 52 * Self.s, height: 52 * Self.s))
        driverCrop.addChild(driver)
        visual.addChild(driverCrop)

        let shine = Art.sprite("glass_shine", scale: Self.s)
        shine.zPosition = 2
        visual.addChild(shine)

        let wiper = Art.sprite("wiper", scale: Self.s)
        wiper.anchorPoint = CGPoint(x: 0.5, y: 4.0 / 38.0)
        wiper.position = Self.local(256, 95)
        wiper.zRotation = -80 * .pi / 180
        wiper.zPosition = 3
        visual.addChild(wiper)

        // A passenger climbing in or out shows inside the door opening, between the glass and the door leaves.
        doorCrop.position = Self.local(160, 99)
        doorCrop.zPosition = 2.5
        doorCrop.maskNode = SKSpriteNode(color: .white, size: CGSize(width: 38 * Self.s, height: 118 * Self.s))
        doorPerson.size = CGSize(width: 63 * Self.s, height: 97 * Self.s)
        doorCrop.addChild(doorPerson)
        doorCrop.isHidden = true
        visual.addChild(doorCrop)

        for (door, home) in [(doorLeft, doorLeftHome), (doorRight, doorRightHome)] {
            door.position = home
            door.zPosition = 3
            visual.addChild(door)
        }

        wheels = Self.wheelAnchors.map { _ in
            let w = Art.sprite("wheel", scale: Self.s)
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
        return chassis.convert(Self.local(310, 150), to: world).x
    }

    /// World x of the rear wheel's centre.
    var rearWheelX: CGFloat { wheels[0].position.x }

    /// World x of the middle of the door.
    var doorX: CGFloat {
        guard let world else { return chassis.position.x }
        return chassis.convert(Self.local(160.5, 150), to: world).x
    }

    /// True if a world point lies inside the bus body (for collecting notes).
    func contains(worldPoint p: CGPoint) -> Bool {
        guard let world else { return false }
        let l = chassis.convert(p, from: world)
        return abs(l.x) < 100 && l.y > -60 && l.y < 72
    }

    /// A passenger appears in the next window; when all three are full the oldest seat is reused.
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
        doorPerson.texture = Art.texture(kind + (waving ? "_wave" : "_stand"))
        doorPerson.alpha = 1 - inside
        let centre = Self.local(128.5 + inside * 10 + 31.5, 62.4 + (1 - climb) * 29 + 48.5)
        doorPerson.position = CGPoint(x: centre.x - doorCrop.position.x, y: centre.y - doorCrop.position.y)
        doorCrop.isHidden = false
    }

    func hideInDoor() {
        doorCrop.isHidden = true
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
                w.position = Self.local(312, 96)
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
        doorLeft.position = CGPoint(x: doorLeftHome.x - 18 * Self.s * doorOpen, y: doorLeftHome.y)
        doorRight.position = CGPoint(x: doorRightHome.x + 18 * Self.s * doorOpen, y: doorRightHome.y)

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
            seats[j].position = CGPoint(x: 0, y: (pop - jig) * Self.s)
        }
        driver.position.y = -bob * 0.4 * Self.s
    }
}
