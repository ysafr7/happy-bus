import SpriteKit

/// The five stop pictures and the three spots where passengers wait (x from the stop's left edge).
struct StopKind {
    let name: String
    let spots: [CGFloat]

    static let all: [StopKind] = [
        StopKind(name: "stop_sign", spots: [-22, 12, 52]),
        StopKind(name: "stop_shelter", spots: [42, 78, 112]),
        StopKind(name: "stop_mushroom", spots: [22, 70, 120]),
        StopKind(name: "stop_farm", spots: [46, 80, 112]),
        StopKind(name: "stop_beach", spots: [24, 60, 96]),
    ]
}

enum Passenger {
    /// The 11 characters from passengers-assets.
    static let all = ["girl", "boy", "gran", "grandpa", "mama", "dad", "toddler", "puppy", "kitten", "bunny", "bear"]
    static let scale: CGFloat = 0.62
}

/// Persistent state of one stop. It outlives the road chunk that shows it,
/// so passengers who already boarded don't reappear when the bus backs up.
final class StopModel {
    let index: Int
    let center: CGFloat
    let kind: StopKind
    var waiting: [String]
    var done = false
    weak var node: StopNode?

    init(index: Int, terrain: Terrain) {
        self.index = index
        center = terrain.stopCenter(index)
        let kinds = Location.current.stopKinds
        let name = kinds[(index - 1) % kinds.count]
        kind = StopKind.all.first { $0.name == name } ?? StopKind.all[0]
        waiting = kind.spots.indices.map { j in
            Passenger.all[Int(noise(Double(index * 3 + j)) * CGFloat(Passenger.all.count)) % Passenger.all.count]
        }
    }
}

/// The stop picture plus the passengers still waiting there. Lives inside a road chunk (chunk-local x).
final class StopNode: SKNode {
    let model: StopModel
    private(set) var people: [SKSpriteNode] = []

    init(model: StopModel, chunkX: CGFloat, terrain: Terrain) {
        self.model = model
        super.init()
        let size = Art.size(model.kind.name)
        let left = model.center - size.width / 2
        let groundTop = max(terrain.height(left), terrain.height(model.center), terrain.height(left + size.width))
        let sign = Art.sprite(model.kind.name)
        sign.anchorPoint = CGPoint(x: 0, y: 0)
        sign.position = CGPoint(x: left - chunkX, y: groundTop + 9)
        sign.zPosition = Z.stops
        addChild(sign)

        let stand = model.waiting.map { Art.texture($0 + "_stand") }
        for (j, kind) in model.waiting.enumerated() {
            let spot = model.kind.spots[model.kind.spots.count - model.waiting.count + j]
            let p = Art.sprite(kind + "_stand", scale: Passenger.scale)
            p.anchorPoint = CGPoint(x: 0.5, y: 3.0 / 86.0)  // feet
            let x = left + spot
            p.position = CGPoint(x: x - chunkX, y: terrain.height(x) + 13)
            p.zPosition = Z.passengers
            // Waiting passengers wave at the bus: stand and wave frames swap every 0.4 s.
            let frames = [stand[j], Art.texture(kind + "_wave")]
            p.run(.sequence([.wait(forDuration: Double(noise(Double(model.index + j))) * 0.4),
                             .repeatForever(.animate(with: frames, timePerFrame: 0.4, resize: false, restore: false))]),
                  withKey: "wave")
            addChild(p)
            people.append(p)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    func popFirstPerson() -> SKSpriteNode? {
        people.isEmpty ? nil : people.removeFirst()
    }

    var firstPerson: SKSpriteNode? { people.first }
}
