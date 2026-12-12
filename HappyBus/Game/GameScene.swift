import SpriteKit

/// One level: the route of the current place (Location.current) from the start station over the hills
/// with seven stops to the finish station, plus the horn.
/// Every frame it runs the level phases (lights → drive → dock → exit → done), reads the buttons,
/// drives the wheels, keeps the bus upright, runs boarding at stops, collects notes, moves the camera
/// and loads road chunks.
final class GameScene: SKScene, SafeAreaScene {
    var safeInsets: UIEdgeInsets = .zero { didSet { layoutHUD() } }
    var onReplay: (() -> Void)?
    var onMap: (() -> Void)?

    private let terrain = Terrain()
    private let world = SKNode()
    private let cam = SKCameraNode()
    private let parallax = Parallax()
    private let hud = HUD()
    private let bus = Bus()
    private var tiles: RoadTiles?

    private var chunks: [Int: RoadChunk] = [:]
    private var pendingSurfaces: Set<Int> = []
    private var stops: [Int: StopModel] = [:]
    private var collectedNotes: Set<Int> = []
    private let renderQueue = DispatchQueue(label: "happybus.road", qos: .userInitiated)

    private var driveSpeed: CGFloat = 0
    private var boarding: Boarding?
    private var passengerCount = 0
    private var noteCount = 0
    private var melodyIndex = 0
    private var lyingTime: TimeInterval = 0
    private var lastTime: TimeInterval = 0
    private var elapsed: CGFloat = 0
    private var isSetUp = false

    // Level: start lights, finish ribbon, passengers getting off.
    private enum Phase { case lights, drive, dock, exit, done }
    private var phase = Phase.lights
    private var phaseTime: CGFloat = 0
    private var startGate: StartGate!
    private var finishGate: FinishGate!
    private var confetti: Confetti!
    private var confettiTimer: CGFloat = 0
    private var riders: [String] = []
    private var leaving: (kind: String, time: CGFloat)?
    private var exited: [(node: SKSpriteNode, targetX: CGFloat, phase: CGFloat, lift: CGFloat)] = []
    private let replayButton = SKNode()
    private let mapButton = SKNode()
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled

    /// Debug aid: launch with `-autodrive YES` to hold the gas pedal (handy in the Simulator).
    private let autodrive = UserDefaults.standard.bool(forKey: "autodrive")
    private let skipStops = UserDefaults.standard.bool(forKey: "skipstops")

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = Location.current.sky
        physicsWorld.gravity = CGVector(dx: 0, dy: -9.8)
        tiles = RoadTiles()

        addChild(world)
        addChild(cam)
        camera = cam
        cam.addChild(parallax)
        cam.addChild(hud)

        hud.onVerse = { [weak self] in self?.honk() }
        hud.onPause = { [weak self] in self?.pauseGame() }
        hud.onResume = { [weak self] in self?.resumeGame() }
        hud.onMap = { [weak self] in self?.goToMap() }

        startGate = StartGate(in: world, terrain: terrain)
        finishGate = FinishGate(in: world, terrain: terrain)
        confetti = Confetti(world: world)
        makeReplayButton()

        var startX = Level.busStartRearWheel - Bus.wheelAnchors[0].x
        // Debug aid: `-startx 16200` puts the bus further along the route with the light already green.
        let debugStart = CGFloat(UserDefaults.standard.double(forKey: "startx"))
        if debugStart > startX {
            startX = debugStart
            startGate.setLight(.green)
            startGate.setLift(1)
            phase = .drive
            riders = ["girl", "bunny", "bear"]
            riders.forEach { bus.seat($0) }
        }
        cam.position = CGPoint(x: cameraTargetX(busX: startX), y: size.height / 2)
        updateChunks(synchronous: true)
        bus.spawn(in: world, physics: physicsWorld, x: startX, terrain: terrain)
        layoutHUD()
        updateParallaxRange()
        parallax.update(cameraX: cam.position.x, time: 0, width: size.width)
        _ = Sound.shared
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layoutHUD()
        cam.position.y = size.height / 2
        updateParallaxRange()
    }

    /// The panorama slides across once between the camera at the start station and at the finish.
    private func updateParallaxRange() {
        let first = cameraTargetX(busX: Level.busStartRearWheel - Bus.wheelAnchors[0].x)
        parallax.cameraRange = first...max(first + 1, Level.worldRight - size.width / 2)
    }

    private func layoutHUD() {
        hud.layout(size: size, insets: safeInsets)
        replayButton.position = CGPoint(x: -size.width / 2 + size.width * 0.22, y: size.height / 2 - size.height * 0.3)
        mapButton.position = CGPoint(x: replayButton.position.x + clamp(size.width * 0.055, 28, 48) * 2.7,
                                     y: replayButton.position.y)
    }

    private func cameraTargetX(busX: CGFloat) -> CGFloat {
        // The camera stops at the finish station, so nothing beyond it shows.
        min(busX + size.width * (0.5 - Tuning.busScreenFraction), Level.worldRight - size.width / 2)
    }

    // MARK: - Pause (parent)

    override var isPaused: Bool {
        didSet {
            // SKView un-pauses the scene when the app comes back; keep the parent's pause.
            if !isPaused && hud.isShowingPause { isPaused = true }
        }
    }

    private func pauseGame() {
        hud.showPause(true)
        isPaused = true
        Music.shared.setDriving(false)
    }

    private func resumeGame() {
        hud.showPause(false)
        isPaused = false
        lastTime = 0
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if !replayButton.isHidden, touches.contains(where: { replayButton.contains($0.location(in: cam)) }) {
            replay()
            return
        }
        if !mapButton.isHidden, touches.contains(where: { mapButton.contains($0.location(in: cam)) }) {
            goToMap()
            return
        }
        hud.touchesBegan(touches)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesMoved(touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesEnded(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesEnded(touches) }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - lastTime)
        lastTime = currentTime
        elapsed += CGFloat(dt)
        let fdt = CGFloat(dt)

        updateLevel(fdt)
        updateDriving(fdt)
        updateBoarding(fdt)
        keepUpright(dt)
        bus.update(dt: fdt, time: elapsed)
        // The song plays while the bus rolls and pauses when it stands still.
        Music.shared.setDriving(!isPaused && abs(driveSpeed) > 15 && abs(bus.velocity.dx) > 10)
        collectNotes()
        updateChunks(synchronous: false)
    }

    override func didSimulatePhysics() {
        let dt = CGFloat(1.0 / 60)
        let target = cameraTargetX(busX: bus.chassis.position.x)
        cam.position.x += (target - cam.position.x) * min(1, dt * 6)
        parallax.update(cameraX: cam.position.x, time: elapsed, width: size.width)
    }

    // MARK: - Level: start and finish

    private func updateLevel(_ dt: CGFloat) {
        phaseTime += dt
        switch phase {
        case .lights:
            // Red, yellow, green, then the barrier lifts and the bus may go.
            startGate.setLight(phaseTime < Level.redTime ? .red : phaseTime < Level.yellowTime ? .yellow : .green)
            if phaseTime >= Level.yellowTime {
                let lift = min(1, (phaseTime - Level.yellowTime) * Level.barrierLiftSpeed)
                startGate.setLift(lift)
                if lift >= 1 { setPhase(.drive) }
            }
        case .drive:
            if boarding == nil, bus.frontX >= Level.ribbonX + 6 {
                finishGate.tear()
                confetti.burst(at: finishGate.archCentre, count: 70)
                Sound.shared.play("pop")
                Sound.shared.play("horn", volume: 0.8)
                bus.honk()
                setPhase(.dock)
            }
        case .dock:
            if abs(Level.dockDoorX - bus.doorX) < 6, abs(bus.velocity.dx) < 14 {
                #if DEBUG
                print("[route] finish at \(Int(elapsed)) s, passengers \(passengerCount)")
                #endif
                bus.doorTarget = 1
                Sound.shared.play("door", volume: 0.7)
                setPhase(.exit)
            }
        case .exit:
            updateExit(dt)
        case .done:
            if phaseTime > 0.6, replayButton.isHidden { showReplay() }
        }

        // Exiting passengers walk to the platform, then hop and wave.
        for (i, e) in exited.enumerated() {
            let p = e.node
            p.alpha = min(1, p.alpha + dt * 4)
            let here = p.position.x <= e.targetX + 0.5
            if !here { p.position.x = max(e.targetX, p.position.x - 110 * dt) }
            let waving = here && sin(elapsed * 5 + e.phase) > -0.3
            p.texture = Art.texture(exitedKinds[i] + (waving ? "_wave" : "_stand"))
            let hop = here ? max(0, sin(elapsed * 4 + e.phase)) * 5 : abs(sin(elapsed * 12)) * 3
            p.position.y = terrain.height(p.position.x) + 13 + e.lift + (reduceMotion ? 0 : hop)
        }

        if phase == .exit || phase == .done, !reduceMotion {
            confettiTimer -= dt
            if confettiTimer <= 0 {
                confettiTimer = 1.6
                for top in finishGate.pillarTops { confetti.burst(at: top, count: 14) }
            }
        }
        confetti.update(dt: dt, time: elapsed)
    }

    private var exitedKinds: [String] = []

    private func setPhase(_ p: Phase) {
        phase = p
        phaseTime = 0
    }

    /// Everyone who rode gets off one by one: climbs out of the door, walks onto the platform and waves.
    private func updateExit(_ dt: CGFloat) {
        let door = bus.doorX
        if leaving == nil, !riders.isEmpty, phaseTime > 0.5,
           exited.last.map({ $0.node.position.x < door - 18 }) ?? true {
            let kind = riders.removeFirst()
            bus.unseat(kind)
            leaving = (kind, 0)
        }
        if var l = leaving {
            l.time += dt
            leaving = l
            bus.showInDoor(l.kind, u: max(0, 1 - l.time / Level.exitClimbTime), time: elapsed)
            if l.time > Level.exitClimbTime {
                bus.hideInDoor()
                leaving = nil
                let p = Art.sprite(l.kind + "_stand", scale: Passenger.scale)
                p.anchorPoint = CGPoint(x: 0.5, y: 3.0 / 86.0)
                p.position = CGPoint(x: door - 6, y: terrain.height(door - 6) + 13)
                p.zPosition = Z.passengers
                p.alpha = 0
                world.addChild(p)
                // Up to 30 people: two rows on the platform, the back row a little higher and behind.
                let n = exited.count
                let back = n % 2 == 1
                p.zPosition = Z.passengers - (back ? 1 : 0)
                exited.append((p, Level.finishX + 290 - CGFloat(n / 2) * 18 - (back ? 9 : 0),
                               CGFloat.random(in: 0...6), back ? 7 : 0))
                exitedKinds.append(l.kind)
                Sound.shared.play("ding", volume: 0.7)
            }
        }
        if leaving == nil, riders.isEmpty, exited.allSatisfy({ $0.node.position.x <= $0.targetX + 0.5 }) {
            setPhase(.done)
        }
    }

    // MARK: - Replay

    private func makeReplayButton() {
        let r = clamp(size.width * 0.055, 28, 48)
        let circle = SKShapeNode(circleOfRadius: r)
        circle.fillColor = Palette.coral
        circle.strokeColor = Palette.plum
        circle.lineWidth = 5
        let shadow = SKShapeNode(circleOfRadius: r)
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        shadow.position.y = -6
        // A circular arrow, drawn in a 40 × 40 box like the design's icon.
        let k = r * 1.1 / 40
        let arc = CGMutablePath()
        arc.addArc(center: .zero, radius: 10 * k, startAngle: 0, endAngle: -.pi * 1.62, clockwise: true)
        let arrow = SKShapeNode(path: arc)
        arrow.strokeColor = Palette.paper
        arrow.lineWidth = 5.5 * k
        arrow.lineCap = .round
        let head = CGMutablePath()
        head.addLines(between: [CGPoint(x: 2 * k, y: 14 * k), CGPoint(x: 10 * k, y: 9 * k), CGPoint(x: 3 * k, y: 3 * k)])
        head.closeSubpath()
        let tip = SKShapeNode(path: head)
        tip.fillColor = Palette.paper
        tip.strokeColor = Palette.paper
        tip.lineWidth = 2 * k
        tip.lineJoin = .round
        for n in [shadow, circle, arrow, tip] { replayButton.addChild(n) }
        replayButton.zPosition = Z.overlay
        replayButton.isHidden = true
        cam.addChild(replayButton)

        // Back to the island map: the depot on a sky-blue button.
        let mapNode = HUD.mapButton(radius: r)
        mapButton.addChild(mapNode)
        mapButton.zPosition = Z.overlay
        mapButton.isHidden = true
        cam.addChild(mapButton)
    }

    private func showReplay() {
        replayButton.isHidden = false
        replayButton.setScale(0)
        let grow = SKAction.scale(to: 1, duration: 0.35)
        grow.timingFunction = { t in  // a little overshoot, like the design's spring
            let s: Float = 2.2
            let u = t - 1
            return u * u * ((s + 1) * u + s) + 1
        }
        replayButton.run(grow)
        mapButton.isHidden = false
        mapButton.setScale(0)
        mapButton.run(.sequence([.wait(forDuration: 0.12), grow]))
        Sound.shared.play("pop", volume: 0.7)
    }

    private func goToMap() {
        Sound.shared.play("pop", volume: 0.7)
        Music.shared.stop()
        hud.showPause(false)
        isPaused = false
        onMap?()
    }

    private func replay() {
        Sound.shared.play("horn")
        Music.shared.stop()
        if let onReplay { onReplay(); return }
        guard let view else { return }
        let scene = GameScene(size: size)
        scene.scaleMode = scaleMode
        scene.safeInsets = safeInsets
        view.presentScene(scene, transition: .fade(with: Location.current.sky, duration: 0.6))
    }

    /// The finish platform: drive the door there by itself, backing up a little if it went past.
    private func dockTarget() -> (CGFloat, CGFloat) {
        let d = Level.dockDoorX - bus.doorX
        let target = d > 0 ? min(Tuning.maxSpeed * 0.6, max(10, d * 1.1)) : max(-40, d * 1.1)
        return (target, Tuning.brakeDeceleration)
    }

    // MARK: - Driving

    private func updateDriving(_ dt: CGFloat) {
        // With -autodrive the gas is let go near each open stop, like a child who wants the passengers.
        // With -skipstops YES it keeps the gas down and drives past every stop.
        let gas = hud.gasHeld || (autodrive && (skipStops || !openStopAhead(within: Tuning.assistDistance)))
        let brake = hud.brakeHeld && !hud.gasHeld
        var target: CGFloat = 0
        var rate = Tuning.idleDeceleration

        if phase == .lights || phase == .exit || phase == .done {
            // Waiting at the light, or parked at the finish: the bus stands still.
            driveSpeed = 0
            bus.setWheelSpeed(0)
            return
        }
        if phase == .dock {
            (target, rate) = dockTarget()
            driveSpeed = approach(driveSpeed, target, rate * dt)
            bus.setWheelSpeed(driveSpeed)
            return
        }

        if boarding != nil {
            target = 0
            rate = Tuning.brakeDeceleration
        } else if gas {
            target = Tuning.maxSpeed
            rate = driveSpeed < 0 ? Tuning.brakeDeceleration : Tuning.acceleration
        } else if brake {
            // Brake to a stop; once stopped, keep holding to back up slowly.
            if driveSpeed > 8 {
                target = 0
                rate = Tuning.brakeDeceleration
            } else {
                target = -Tuning.reverseSpeed
                rate = Tuning.reverseAcceleration
            }
        }

        if boarding == nil { (target, rate) = assistStop(target: target, rate: rate, gas: gas, brake: brake) }
        if target < 0, bus.rearWheelX < Level.busStartRearWheel + 20 {
            target = 0
            rate = Tuning.brakeDeceleration
        }

        driveSpeed = approach(driveSpeed, target, rate * dt)
        bus.setWheelSpeed(driveSpeed)

        // Start boarding when the door stands at a stop and the bus has (almost) stopped.
        if boarding == nil, abs(bus.velocity.dx) < Tuning.boardingMaxSpeed, abs(driveSpeed) < Tuning.boardingMaxSpeed,
           let stop = nearbyStops().first(where: { !$0.done && abs($0.center - bus.doorX) < Tuning.boardingDistance }) {
            startBoarding(stop)
        }
    }

    /// The game helps the child stop: if the gas is let go within 240 points of a stop, the bus rolls on
    /// and stops with the door at the stop. Holding the gas drives past the stop without picking anyone up
    /// (the stop stays open, so the child can back up to it).
    private func assistStop(target: CGFloat, rate: CGFloat, gas: Bool, brake: Bool) -> (CGFloat, CGFloat) {
        let door = bus.doorX
        let open = nearbyStops().filter { !$0.done }
        if !gas, !brake, driveSpeed >= 0, let stop = open.map({ $0.center - door }).filter({ $0 > 0 && $0 < Tuning.assistDistance }).min() {
            var cap = max(0, (stop - 6) * 1.3)
            if stop > 20 { cap = max(cap, 30) }
            cap = min(cap, max(driveSpeed, 30))  // roll on, never speed up beyond a crawl
            return (cap, cap < driveSpeed ? Tuning.brakeDeceleration : Tuning.acceleration)
        }
        if target < 0, let stop = open.map({ ($0, $0.center - door) }).filter({ $0.1 < 0 && $0.1 > -Tuning.assistDistance }).max(by: { $0.1 < $1.1 }) {
            let d = -stop.1
            var cap = max(0, (d - 6) * 1.3)
            if d > 20 { cap = max(cap, 30) }
            if cap < -target { return (-cap, max(rate, Tuning.brakeDeceleration)) }
        }
        return (target, rate)
    }

    private func openStopAhead(within distance: CGFloat) -> Bool {
        let door = bus.doorX
        return nearbyStops().contains { !$0.done && $0.center - door > -Tuning.boardingDistance && $0.center - door < distance }
    }

    private func nearbyStops() -> [StopModel] {
        let x = bus.chassis.position.x
        return terrain.stops(from: x - 600, to: x + 600).map(stopModel)
    }

    private func stopModel(_ i: Int) -> StopModel {
        if let s = stops[i] { return s }
        let s = StopModel(index: i, terrain: terrain)
        stops[i] = s
        return s
    }

    // MARK: - Never lose: no flipping

    private func keepUpright(_ dt: TimeInterval) {
        let body = bus.body
        let diff = normalizedAngle(bus.chassis.zRotation - terrain.slope(bus.chassis.position.x))
        if abs(diff) > Tuning.tiltLimit {
            // Gently turn the bus back towards the road's angle.
            let excess = diff - (diff > 0 ? Tuning.tiltLimit : -Tuning.tiltLimit)
            let targetSpin = -excess * 5
            body.angularVelocity += (targetSpin - body.angularVelocity) * min(1, CGFloat(dt) * 10)
        }
        body.angularVelocity = clamp(body.angularVelocity, -4, 4)

        // Lying on its side or roof for more than a second: hop back onto the wheels.
        if abs(diff) > Tuning.lyingAngle {
            lyingTime += dt
            if lyingTime > Tuning.recoverAfter {
                lyingTime = 0
                driveSpeed = 0
                bus.recover(at: bus.chassis.position.x, terrain: terrain)
                Sound.shared.play("boing")
            }
        } else {
            lyingTime = 0
        }
    }

    // MARK: - Horn (verse 2)

    private func honk() {
        Sound.shared.play("horn")
        bus.honk()
    }

    // MARK: - Boarding

    private final class Boarding {
        enum Phase { case opening, walking, climbing, waiting, closing }
        let stop: StopModel
        var phase = Phase.opening
        var timer: CGFloat = 0
        var walker: SKSpriteNode?
        var climber: String?
        init(stop: StopModel) { self.stop = stop }
    }

    private func startBoarding(_ stop: StopModel) {
        boarding = Boarding(stop: stop)
        bus.doorTarget = 1
        Sound.shared.play("door", volume: 0.7)
    }

    private func updateBoarding(_ dt: CGFloat) {
        guard let b = boarding else { return }
        b.timer += dt
        switch b.phase {
        case .opening:
            if b.timer > 0.35 { b.phase = .walking; b.timer = 0 }
        case .walking:
            guard let node = b.stop.node, let person = b.walker ?? node.firstPerson else {
                b.phase = .waiting; b.timer = 0
                return
            }
            if b.walker == nil {
                b.walker = person
                person.removeAction(forKey: "wave")
                if let kind = b.stop.waiting.first { person.texture = Art.texture(kind + "_stand") }
            }
            // Hop towards the door (positions are local to the road chunk that holds the stop).
            guard let chunkNode = node.parent else { return }
            let doorLocal = bus.doorX - chunkNode.position.x
            let dx = doorLocal - person.position.x
            let step = min(abs(dx), Tuning.passengerWalkSpeed * dt)
            person.position.x += dx < 0 ? -step : step
            person.xScale = dx < 0 ? -abs(person.xScale) : abs(person.xScale)
            let hop = abs(sin(elapsed * 12)) * 4
            person.position.y = terrain.height(person.position.x + chunkNode.position.x) + 13 + hop
            if abs(dx) < 2 {
                // At the door: the passenger leaves the road and climbs in (see `.climbing`).
                _ = node.popFirstPerson()
                b.walker = nil
                person.removeFromParent()
                b.climber = b.stop.waiting.removeFirst()
                b.phase = .climbing; b.timer = 0
            }
        case .climbing:
            // Step up into the doorway, wave from it, then go inside and appear in a window.
            guard let kind = b.climber else { b.phase = .walking; return }
            bus.showInDoor(kind, u: min(1, b.timer / Level.doorClimbTime), time: elapsed)
            // Meanwhile the next passenger already walks up and waits just beside the door.
            if let node = b.stop.node, let chunkNode = node.parent, let next = node.firstPerson {
                if next.action(forKey: "wave") != nil, let k = b.stop.waiting.first {
                    next.removeAction(forKey: "wave")
                    next.texture = Art.texture(k + "_stand")
                }
                let door = bus.doorX - chunkNode.position.x
                let target = next.position.x < door ? door - 24 : door + 24
                let dx = target - next.position.x
                if abs(dx) > 1 {
                    next.position.x += dx < 0 ? -min(-dx, Tuning.passengerWalkSpeed * dt) : min(dx, Tuning.passengerWalkSpeed * dt)
                    next.xScale = dx < 0 ? -abs(next.xScale) : abs(next.xScale)
                    let hop = abs(sin(elapsed * 12)) * 4
                    next.position.y = terrain.height(next.position.x + chunkNode.position.x) + 13 + hop
                }
            }
            if b.timer > Level.doorClimbTime {
                bus.hideInDoor()
                b.climber = nil
                b.phase = .walking; b.timer = 0
                passengerBoarded(kind)
            }
        case .waiting:
            if b.timer > 0.5 {
                b.phase = .closing; b.timer = 0
                bus.doorTarget = 0
                Sound.shared.play("door", volume: 0.6)
            }
        case .closing:
            if b.timer > 0.4 {
                #if DEBUG
                print("[stop] \(b.stop.index) done at \(Int(elapsed)) s, left \(b.stop.waiting.count), total \(passengerCount)")
                #endif
                b.stop.done = true
                boarding = nil
            }
        }
    }

    private func passengerBoarded(_ kind: String) {
        bus.seat(kind)
        riders.append(kind)
        Sound.shared.play("ding")
        Sound.shared.play("pop", volume: 0.6)
        passengerCount += 1
        hud.setCounts(passengers: passengerCount, notes: noteCount)
    }

    // MARK: - Notes on the road

    private func collectNotes() {
        let busX = bus.chassis.position.x
        let near = Int(floor(busX / RoadChunk.width))
        for i in (near - 1)...(near + 1) {
            guard let chunk = chunks[i] else { continue }
            for (id, note) in chunk.notes {
                let p = CGPoint(x: note.position.x + chunk.x0, y: note.position.y)
                guard abs(p.x - busX) < 130, bus.contains(worldPoint: p) else { continue }
                chunk.notes[id] = nil
                collectedNotes.insert(id)
                Sound.shared.play("note_" + Melody.verse[melodyIndex % Melody.verse.count])
                melodyIndex += 1
                noteCount += 1
                hud.setCounts(passengers: passengerCount, notes: noteCount)
                note.removeAllActions()
                note.run(.sequence([.group([.moveBy(x: 0, y: 30, duration: 0.25), .scale(to: 1.6, duration: 0.25),
                                            .fadeOut(withDuration: 0.25)]),
                                    .removeFromParent()]))
            }
        }
    }

    /// Chains of 3–5 notes hang over the road, more often on climbs and hilltops; none near stops.
    private func addNotes(to chunk: RoadChunk) {
        let spacing: CGFloat = 300
        let x0 = chunk.x0
        let first = Int(ceil(x0 / spacing)), last = Int(floor((x0 + RoadChunk.width - 1) / spacing))
        guard first <= last else { return }
        let stopCenters = terrain.stops(from: x0 - 600, to: x0 + RoadChunk.width + 600).map { terrain.stopCenter($0) }
        for j in first...last {
            let start = CGFloat(j) * spacing + noise(Double(j) + 5) * 60
            guard start > Level.startLineX + 100, start < Level.finishX - 260 else { continue }
            let climbing = terrain.slope(start + 60) > 0.06
            let summit = terrain.height(start + 60) > terrain.height(start - 60) && terrain.height(start + 60) > terrain.height(start + 180)
            let chance: CGFloat = (climbing || summit) ? 0.85 : 0.35
            guard noise(Double(j) * 3.1) < chance else { continue }
            let count = 3 + Int(noise(Double(j) + 11) * 3)
            // Each chain has its own note shape; colours run through the palette along the chain.
            let shapes = Art.NoteShape.allCases
            let shape = shapes[Int(noise(Double(j) * 1.7 + 3) * CGFloat(shapes.count)) % shapes.count]
            let colorStart = Int(noise(Double(j) * 2.3 + 9) * CGFloat(Art.noteColors.count))
            let noteSize = Art.noteSize(shape)
            let spacing: CGFloat = shape == .beamed ? 46 : 34
            for k in 0..<count {
                let x = start + CGFloat(k) * spacing
                let id = j * 8 + k
                guard !collectedNotes.contains(id), !stopCenters.contains(where: { abs(x - $0) < 170 }) else { continue }
                let arc = 10 * sin(CGFloat(k) / CGFloat(max(1, count - 1)) * .pi)
                let color = Art.noteColors[(colorStart + k) % Art.noteColors.count]
                let n = SKSpriteNode(texture: Art.note(color, shape: shape),
                                     size: CGSize(width: noteSize.width * 22 / 30, height: noteSize.height * 27 / 36))
                n.position = CGPoint(x: x - x0, y: terrain.height(x) + 64 + arc)
                n.zPosition = Z.notes
                n.run(.sequence([.wait(forDuration: Double(k) * 0.15),
                                 .repeatForever(.sequence([.moveBy(x: 0, y: 3, duration: 0.5),
                                                           .moveBy(x: 0, y: -3, duration: 0.5)]))]))
                chunk.node.addChild(n)
                chunk.notes[id] = n
            }
        }
    }

    // MARK: - Road chunks

    private func updateChunks(synchronous: Bool) {
        let left = cam.position.x - size.width / 2, right = cam.position.x + size.width / 2
        let first = Int(floor(left / RoadChunk.width)) - 1
        let last = Int(floor(right / RoadChunk.width)) + 1
        let visible = Int(floor(left / RoadChunk.width))...Int(floor(right / RoadChunk.width))
        for i in first...last where chunks[i] == nil {
            // At launch only the chunks on screen are drawn right away; the rest are drawn in the background.
            makeChunk(i, synchronous: synchronous && visible.contains(i))
        }
        for (i, chunk) in chunks where i < first - 1 || i > last + 1 {
            if let b = boarding, chunk.stopNodes.contains(where: { $0.model === b.stop }) { continue }
            chunk.node.removeFromParent()
            chunks[i] = nil
        }
    }

    private func makeChunk(_ i: Int, synchronous: Bool) {
        let chunk = RoadChunk(index: i, terrain: terrain)
        world.addChild(chunk.node)
        chunks[i] = chunk
        for s in terrain.stops(from: chunk.x0, to: chunk.x0 + RoadChunk.width) {
            let model = stopModel(s)
            let node = StopNode(model: model, chunkX: chunk.x0, terrain: terrain)
            chunk.node.addChild(node)
            chunk.stopNodes.append(node)
            model.node = node
        }
        addNotes(to: chunk)

        guard let tiles else { return }
        let scale = view?.contentScaleFactor ?? 2
        if let (image, size) = SurfaceCache.shared.take(i, scale: scale, location: Location.current.id) {
            chunk.setSurface(image, size: size)
            return
        }
        if synchronous {
            if let (image, size) = RoadChunk.renderSurface(index: i, terrain: terrain, tiles: tiles, scale: scale) {
                chunk.setSurface(image, size: size)
            }
            return
        }
        guard !pendingSurfaces.contains(i) else { return }
        pendingSurfaces.insert(i)
        let terrain = terrain
        renderQueue.async { [weak self] in
            let result = RoadChunk.renderSurface(index: i, terrain: terrain, tiles: tiles, scale: scale)
            DispatchQueue.main.async {
                guard let self else { return }
                self.pendingSurfaces.remove(i)
                guard let (image, size) = result, let chunk = self.chunks[i], chunk === self.chunks[i] else { return }
                chunk.setSurface(image, size: size)
            }
        }
    }
}
