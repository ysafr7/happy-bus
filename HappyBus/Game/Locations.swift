import SpriteKit
import UIKit

/// The ten places on the island map (design: "Happy Bus: карта островов").
/// Every place plays the same route (start → 7 stops → finish) with its own panorama, sky, ground and stops.
struct Location {
    let id: String
    let name: String
    /// Centre of the badge on the map, in the design's 844 × 390 picture (y down).
    let mapPos: CGPoint
    let sky: UIColor
    let night: Bool
    let stopKinds: [String]
    /// Small things by the road, picked by noise.
    let props: [String]
    /// Whether the ground and road-edge tiles have their own colour (otherwise the green village tiles).
    let ownGround: Bool

    var groundTile: String { ownGround ? "ground_fill_\(id)" : "ground_fill" }
    var edgeTile: String { ownGround ? "road_edge_\(id)" : "road_grass_edge" }
    var land: String { "land_\(id)" }
    var badge: String { "badge_\(id)" }

    private static let city = ["stop_shelter", "stop_sign", "stop_shelter", "stop_mushroom", "stop_sign", "stop_shelter", "stop_sign"]
    private static let green = ["prop_flower", "prop_stone", "prop_bush"]

    static let all: [Location] = [
        Location(id: "village", name: "Деревня", mapPos: CGPoint(x: 96, y: 272), sky: UIColor(hex: 0x8FD3F4), night: false,
                 stopKinds: ["stop_shelter", "stop_mushroom", "stop_farm", "stop_beach", "stop_sign", "stop_mushroom", "stop_shelter"],
                 props: green, ownGround: false),
        Location(id: "london", name: "Лондон", mapPos: CGPoint(x: 176, y: 128), sky: UIColor(hex: 0xBFE1F5), night: false,
                 stopKinds: city, props: green, ownGround: true),
        Location(id: "new_york", name: "Нью-Йорк", mapPos: CGPoint(x: 268, y: 262), sky: UIColor(hex: 0x2B2350), night: true,
                 stopKinds: city, props: ["prop_stone", "prop_bush"], ownGround: true),
        Location(id: "snow_forest", name: "Снежный лес", mapPos: CGPoint(x: 430, y: 92), sky: UIColor(hex: 0xCFE8F7), night: false,
                 stopKinds: ["stop_sign", "stop_mushroom", "stop_shelter", "stop_mushroom", "stop_sign", "stop_shelter", "stop_mushroom"],
                 props: ["prop_stone", "prop_bush"], ownGround: true),
        Location(id: "kyiv", name: "Киев", mapPos: CGPoint(x: 540, y: 100), sky: UIColor(hex: 0xBFE3F7), night: false,
                 stopKinds: city, props: green, ownGround: true),
        Location(id: "malaga", name: "Малага", mapPos: CGPoint(x: 430, y: 296), sky: UIColor(hex: 0x8FD3F4), night: false,
                 stopKinds: ["stop_beach", "stop_shelter", "stop_beach", "stop_sign", "stop_beach", "stop_shelter", "stop_beach"],
                 props: ["prop_stone", "prop_flower"], ownGround: true),
        Location(id: "safari", name: "Сафари", mapPos: CGPoint(x: 540, y: 292), sky: UIColor(hex: 0xFFE1A8), night: false,
                 stopKinds: ["stop_sign", "stop_farm", "stop_sign", "stop_mushroom", "stop_sign", "stop_farm", "stop_sign"],
                 props: ["prop_stone", "prop_bush"], ownGround: true),
        Location(id: "italy", name: "Италия", mapPos: CGPoint(x: 680, y: 160), sky: UIColor(hex: 0xFFE2B0), night: false,
                 stopKinds: city, props: green, ownGround: true),
        Location(id: "france", name: "Франция", mapPos: CGPoint(x: 782, y: 118), sky: UIColor(hex: 0xBFE3F7), night: false,
                 stopKinds: city, props: green, ownGround: true),
        Location(id: "japan", name: "Япония", mapPos: CGPoint(x: 742, y: 286), sky: UIColor(hex: 0xCDEBFA), night: false,
                 stopKinds: ["stop_shelter", "stop_mushroom", "stop_sign", "stop_shelter", "stop_mushroom", "stop_sign", "stop_shelter"],
                 props: green, ownGround: false),
    ]

    static func named(_ id: String) -> Location? { all.first { $0.id == id } }

    /// The place being played. The map sets it before the game scene is made.
    static var current: Location = named(UserDefaults.standard.string(forKey: "location") ?? "") ?? all[0]
}

/// The map's road network: a ring through all places, starting at the bus depot on the home island.
enum MapRoads {
    static let depot = "depot"
    static let depotPos = CGPoint(x: 178, y: 214)
    static let edges: [(String, String)] = [
        ("depot", "village"), ("village", "new_york"), ("new_york", "malaga"), ("malaga", "safari"),
        ("safari", "japan"), ("japan", "france"), ("france", "italy"), ("italy", "kyiv"),
        ("kyiv", "snow_forest"), ("snow_forest", "london"), ("london", "depot"),
    ]

    static func position(_ id: String) -> CGPoint {
        id == depot ? depotPos : (Location.named(id)?.mapPos ?? depotPos)
    }

    /// Shortest path along the roads, as a list of place ids from `from` to `to`.
    static func route(from: String, to: String) -> [String] {
        var adj: [String: [String]] = [:]
        for (a, b) in edges { adj[a, default: []].append(b); adj[b, default: []].append(a) }
        guard adj[from] != nil, adj[to] != nil else { return [from, to] }
        var dist: [String: CGFloat] = [from: 0]
        var prev: [String: String] = [:]
        var open = Set(adj.keys)
        while let u = open.min(by: { dist[$0, default: .infinity] < dist[$1, default: .infinity] }) {
            open.remove(u)
            if u == to { break }
            for v in adj[u, default: []] where open.contains(v) {
                let p = position(u), q = position(v)
                let d = dist[u, default: .infinity] + hypot(q.x - p.x, q.y - p.y)
                if d < dist[v, default: .infinity] { dist[v] = d; prev[v] = u }
            }
        }
        var path = [to]
        while let last = path.first, last != from, let p = prev[last] { path.insert(p, at: 0) }
        return path
    }
}
