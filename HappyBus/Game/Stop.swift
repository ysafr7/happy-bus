import SpriteKit

/// The stop pictures and the three spots where passengers wait (x from the stop's left edge).
/// The first two spots are the design's ("Happy Bus: уровни по локациям"); the third person stands
/// 30 points right of the second, so every stop still has 3 passengers (21 on the route).
struct StopKind {
    let name: String
    let spots: [CGFloat]

    static let all: [StopKind] = [
        StopKind(name: "stop_london_shelter", spots: [70, 100, 130]),
        StopKind(name: "stop_london_phone", spots: [44, 108, 138]),
        StopKind(name: "stop_london_postbox", spots: [64, 82, 112]),
        StopKind(name: "stop_ny_subway", spots: [50, 100, 130]),
        StopKind(name: "stop_ny_hydrant", spots: [60, 76, 106]),
        StopKind(name: "stop_ny_hotdog", spots: [36, 132, 162]),
        StopKind(name: "stop_snow_hut", spots: [56, 96, 126]),
        StopKind(name: "stop_snow_sled", spots: [52, 92, 122]),
        StopKind(name: "stop_snow_igloo", spots: [36, 128, 158]),
        StopKind(name: "stop_malaga_tiles", spots: [50, 100, 130]),
        StopKind(name: "stop_malaga_chiringuito", spots: [34, 150, 180]),
        StopKind(name: "stop_malaga_umbrella", spots: [70, 92, 122]),
        StopKind(name: "stop_italy_loggia", spots: [56, 96, 126]),
        StopKind(name: "stop_italy_vespa", spots: [40, 56, 86]),
        StopKind(name: "stop_italy_gelato", spots: [108, 128, 158]),
        StopKind(name: "stop_france_metro", spots: [56, 96, 126]),
        StopKind(name: "stop_france_morris", spots: [80, 118, 148]),
        StopKind(name: "stop_france_bakery", spots: [30, 134, 164]),
        StopKind(name: "stop_kyiv_shelter", spots: [52, 98, 128]),
        StopKind(name: "stop_kyiv_kvas", spots: [26, 44, 74]),
        StopKind(name: "stop_kyiv_chestnut", spots: [24, 100, 130]),
        StopKind(name: "stop_safari_hut", spots: [52, 98, 128]),
        StopKind(name: "stop_safari_giraffe_sign", spots: [52, 108, 138]),
        StopKind(name: "stop_safari_tent", spots: [92, 112, 142]),
        StopKind(name: "stop_japan_shelter", spots: [56, 96, 126]),
        StopKind(name: "stop_japan_lantern", spots: [62, 80, 110]),
        StopKind(name: "stop_japan_torii", spots: [52, 88, 118]),
        StopKind(name: "stop_sign", spots: [48, 74, 104]),
        StopKind(name: "stop_beach", spots: [36, 80, 110]),
        StopKind(name: "stop_shelter", spots: [60, 90, 120]),
        StopKind(name: "stop_mushroom", spots: [30, 110, 140]),
        StopKind(name: "stop_farm", spots: [60, 88, 118]),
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
