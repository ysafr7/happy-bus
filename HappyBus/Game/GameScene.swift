import SpriteKit

/// The one scene of the MVP: level 1 "Колёса крутятся" as an endless drive, plus the horn of level 2.
/// Every frame it reads the buttons, drives the wheels, keeps the bus upright, runs boarding at stops,
/// collects notes, moves the camera and loads road chunks.
final class GameScene: SKScene {
    var safeInsets: UIEdgeInsets = .zero { didSet { layoutHUD() } }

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

    /// Debug aid: launch with `-autodrive YES` to hold the gas pedal (handy in the Simulator).
    private let autodrive = UserDefaults.standard.bool(forKey: "autodrive")

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = Palette.sky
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

        let startX: CGFloat = 200
        cam.position = CGPoint(x: cameraTargetX(busX: startX), y: size.height / 2)
        updateChunks(synchronous: true)
        bus.spawn(in: world, physics: physicsWorld, x: startX, terrain: terrain)
        layoutHUD()
        parallax.update(cameraX: cam.position.x, time: 0, width: size.width)
        _ = Sound.shared
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layoutHUD()
        cam.position.y = size.height / 2
    }

    private func layoutHUD() {
        hud.layout(size: size, insets: safeInsets)
    }

    private func cameraTargetX(busX: CGFloat) -> CGFloat {
        busX + size.width * (0.5 - Tuning.busScreenFraction)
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
    }

    private func resumeGame() {
        hud.showPause(false)
        isPaused = false
        lastTime = 0
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesBegan(touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesMoved(touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesEnded(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { hud.touchesEnded(touches) }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - lastTime)
        lastTime = currentTime
        elapsed += CGFloat(dt)
        let fdt = CGFloat(dt)

        updateDriving(fdt)
        updateBoarding(fdt)
        keepUpright(dt)
        bus.update(dt: fdt, time: elapsed)
        collectNotes()
        updateChunks(synchronous: false)
    }

    override func didSimulatePhysics() {
        let dt = CGFloat(1.0 / 60)
        let target = cameraTargetX(busX: bus.chassis.position.x)
        cam.position.x += (target - cam.position.x) * min(1, dt * 6)
        parallax.update(cameraX: cam.position.x, time: elapsed, width: size.width)
    }

    // MARK: - Driving

    private func updateDriving(_ dt: CGFloat) {
        let gas = hud.gasHeld || autodrive
        let brake = hud.brakeHeld && !hud.gasHeld
        var target: CGFloat = 0
        var rate = Tuning.idleDeceleration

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

        if boarding == nil { (target, rate) = assistStop(target: target, rate: rate) }

        driveSpeed = approach(driveSpeed, target, rate * dt)
        bus.setWheelSpeed(driveSpeed)

        // Start boarding when the door stands at a stop and the bus has (almost) stopped.
        if boarding == nil, abs(bus.velocity.dx) < Tuning.boardingMaxSpeed, abs(driveSpeed) < Tuning.boardingMaxSpeed,
           let stop = nearbyStops().first(where: { !$0.done && abs($0.center - bus.doorX) < Tuning.boardingDistance }) {
            startBoarding(stop)
        }
    }

    /// The game helps the child stop: within 240 points of a stop the bus slows so the door ends up at the stop.
    private func assistStop(target: CGFloat, rate: CGFloat) -> (CGFloat, CGFloat) {
        let door = bus.doorX
        let open = nearbyStops().filter { !$0.done }
        if target > 0, let stop = open.map({ ($0, $0.center - door) }).filter({ $0.1 > 0 && $0.1 < Tuning.assistDistance }).min(by: { $0.1 < $1.1 }) {
            let d = stop.1
            var cap = max(0, (d - 6) * 1.3)
            if d > 20 { cap = max(cap, 30) }
            if cap < target { return (cap, max(rate, Tuning.brakeDeceleration)) }
        }
        if target < 0, let stop = open.map({ ($0, $0.center - door) }).filter({ $0.1 < 0 && $0.1 > -Tuning.assistDistance }).max(by: { $0.1 < $1.1 }) {
            let d = -stop.1
            var cap = max(0, (d - 6) * 1.3)
            if d > 20 { cap = max(cap, 30) }
            if cap < -target { return (-cap, max(rate, Tuning.brakeDeceleration)) }
        }
        return (target, rate)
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
        enum Phase { case opening, walking, waiting, closing }
        let stop: StopModel
        var phase = Phase.opening
        var timer: CGFloat = 0
        var walker: SKSpriteNode?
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
                _ = node.popFirstPerson()
                b.walker = nil
                let kind = b.stop.waiting.removeFirst()
                person.run(.sequence([.group([.scale(to: 0.3, duration: 0.18), .fadeOut(withDuration: 0.18)]),
                                      .removeFromParent()]))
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
                b.stop.done = true
                boarding = nil
            }
        }
    }

    private func passengerBoarded(_ kind: String) {
        bus.seat(kind)
        Sound.shared.play("ding")
        Sound.shared.play("pop", volume: 0.6)
        passengerCount += 1
        hud.setCounts(passengers: passengerCount, notes: noteCount)
        flyBonusNotes(from: bus.doorPoint)
    }

    /// Three notes burst out of the door and fly into the note counter.
    private func flyBonusNotes(from worldPoint: CGPoint) {
        let start = cam.convert(worldPoint, from: world)
        let target = hud.noteTarget
        for i in 0..<3 {
            let n = SKSpriteNode(texture: Art.note, size: CGSize(width: 22, height: 27))
            n.position = start
            n.zPosition = Z.flyingNotes
            n.setScale(0.2)
            cam.addChild(n)
            let burst = CGVector(dx: CGFloat(i - 1) * 34, dy: 46 + CGFloat(i % 2) * 14)
            let out = SKAction.group([.move(by: burst, duration: 0.28), .scale(to: 1.1, duration: 0.28)])
            out.timingMode = .easeOut
            let fly = SKAction.move(to: target, duration: 0.5)
            fly.timingMode = .easeIn
            n.run(.sequence([
                .wait(forDuration: Double(i) * 0.12), out, .group([fly, .scale(to: 0.8, duration: 0.5)]),
                .run { [weak self] in
                    guard let self else { return }
                    self.noteCount += 1
                    self.hud.setCounts(passengers: self.passengerCount, notes: self.noteCount)
                },
                .removeFromParent(),
            ]))
        }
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
            guard start > 500 else { continue }
            let climbing = terrain.slope(start + 60) > 0.06
            let summit = terrain.height(start + 60) > terrain.height(start - 60) && terrain.height(start + 60) > terrain.height(start + 180)
            let chance: CGFloat = (climbing || summit) ? 0.85 : 0.35
            guard noise(Double(j) * 3.1) < chance else { continue }
            let count = 3 + Int(noise(Double(j) + 11) * 3)
            for k in 0..<count {
                let x = start + CGFloat(k) * 34
                let id = j * 8 + k
                guard !collectedNotes.contains(id), !stopCenters.contains(where: { abs(x - $0) < 170 }) else { continue }
                let arc = 10 * sin(CGFloat(k) / CGFloat(max(1, count - 1)) * .pi)
                let n = SKSpriteNode(texture: Art.note, size: CGSize(width: 22, height: 27))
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
        if let (image, size) = SurfaceCache.shared.take(i, scale: scale) {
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
