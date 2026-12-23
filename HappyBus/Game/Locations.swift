import SpriteKit
import UIKit

/// One big thing by the road (an elephant, a red double-decker, a palm…), from the design's roadside slots.
struct Roadside {
    let name: String
    let scale: CGFloat
    let flipped: Bool
    /// The point that stands on the ground, in the picture's points from its top left (the design's ax, ay).
    let foot: CGPoint
    /// Things on wheels or on four legs lean with the road; trees, poles and the snowman stay upright.
    var leans: Bool { ["london_double_decker", "ny_taxi", "safari_elephant", "safari_lion"].contains(name) }
}

/// The ten places on the island map (design: "Happy Bus: карта островов"), with the level art of
/// "Happy Bus: уровни по локациям". Every place plays the same route (start → 7 stops → finish)
/// with its own stations, stops, roadside objects, ground and background.
struct Location {
    let id: String
    let name: String
    /// Centre of the badge on the map, in the design's 844 × 390 picture (y down).
    let mapPos: CGPoint
    let sky: UIColor
    /// Colour of the earth under the road (plain fill outside the green places).
    let ground: UIColor
    /// The three stop pictures, used in turn by the 7 stops.
    let stopKinds: [String]
    /// The design's 5 roadside slots, repeated along the route; nil leaves a slot empty.
    let roadside: [Roadside?]

    /// Village and Japan have the grass tiles under the road and the grass edge along it.
    var green: Bool { id == "village" || id == "japan" }
    /// The village keeps the hills and clouds; every other place has its wide panorama.
    var panorama: String? { id == "village" ? nil : "bd_\(id)" }
    /// A tiled picture for the earth instead of the plain colour.
    var groundTile: String? { green ? "ground_fill" : (id == "kyiv" ? "cobble_kyiv" : nil) }
    var stationStart: String { "station_start_\(id)" }
    var stationFinish: String { "station_finish_\(id)" }
    var badge: String { "badge_\(id)" }

    private static func r(_ name: String, _ scale: CGFloat = 1, flip: Bool = false) -> Roadside {
        let feet: [String: CGPoint] = [
            "safari_baobab": CGPoint(x: 60, y: 140), "safari_elephant": CGPoint(x: 58, y: 82),
            "safari_lion": CGPoint(x: 56, y: 74), "safari_giraffe": CGPoint(x: 34, y: 134),
            "london_double_decker": CGPoint(x: 53, y: 64), "ny_taxi": CGPoint(x: 46, y: 58),
            "snow_snowman": CGPoint(x: 43, y: 115), "malaga_umbrella": CGPoint(x: 35, y: 40),
            "malaga_palm": CGPoint(x: 44, y: 126), "kyiv_chestnut": CGPoint(x: 42, y: 103),
        ]
        return Roadside(name: name, scale: scale, flipped: flip, foot: feet[name] ?? .zero)
    }

    static let all: [Location] = [
        Location(id: "village", name: "Деревня", mapPos: CGPoint(x: 96, y: 272), sky: UIColor(hex: 0x8FD3F4),
                 ground: UIColor(hex: 0x6CC24A), stopKinds: ["stop_shelter", "stop_mushroom", "stop_farm"], roadside: []),
        Location(id: "london", name: "Лондон", mapPos: CGPoint(x: 176, y: 128), sky: UIColor(hex: 0xBFE1F5),
                 ground: UIColor(hex: 0xB9B3CC), stopKinds: ["stop_london_shelter", "stop_london_phone", "stop_london_postbox"],
                 roadside: [nil, r("london_double_decker"), nil, nil, r("london_double_decker", flip: true)]),
        Location(id: "new_york", name: "Нью-Йорк", mapPos: CGPoint(x: 268, y: 262), sky: UIColor(hex: 0x2B2350),
                 ground: UIColor(hex: 0x4A3F6B), stopKinds: ["stop_ny_subway", "stop_ny_hydrant", "stop_ny_hotdog"],
                 roadside: [nil, r("ny_taxi"), nil, r("ny_taxi", flip: true), nil]),
        Location(id: "snow_forest", name: "Снежный лес", mapPos: CGPoint(x: 430, y: 92), sky: UIColor(hex: 0xCFE8F7),
                 ground: UIColor(hex: 0xFFFFFF), stopKinds: ["stop_snow_hut", "stop_snow_sled", "stop_snow_igloo"],
                 roadside: [nil, nil, r("snow_snowman", 0.9), nil, nil]),
        Location(id: "kyiv", name: "Киев", mapPos: CGPoint(x: 540, y: 100), sky: UIColor(hex: 0xBFE3F7),
                 ground: UIColor(hex: 0xBDB2A2), stopKinds: ["stop_kyiv_shelter", "stop_kyiv_kvas", "stop_kyiv_chestnut"],
                 roadside: [nil, r("kyiv_chestnut"), nil, nil, r("kyiv_chestnut")]),
        Location(id: "malaga", name: "Малага", mapPos: CGPoint(x: 430, y: 296), sky: UIColor(hex: 0x8FD3F4),
                 ground: UIColor(hex: 0xF2D9A6), stopKinds: ["stop_malaga_tiles", "stop_malaga_chiringuito", "stop_malaga_umbrella"],
                 roadside: [r("malaga_palm", 0.9), r("malaga_umbrella"), nil, r("malaga_palm", 0.8), r("malaga_umbrella")]),
        Location(id: "safari", name: "Сафари", mapPos: CGPoint(x: 540, y: 292), sky: UIColor(hex: 0xFFE1A8),
                 ground: UIColor(hex: 0xE9C46A), stopKinds: ["stop_safari_hut", "stop_safari_giraffe_sign", "stop_safari_tent"],
                 roadside: [r("safari_lion", 0.85), r("safari_baobab"), r("safari_giraffe"), r("safari_elephant", flip: true),
                            r("safari_baobab", 0.9)]),
        Location(id: "italy", name: "Италия", mapPos: CGPoint(x: 680, y: 160), sky: UIColor(hex: 0xFFE2B0),
                 ground: UIColor(hex: 0xD9C9A3), stopKinds: ["stop_italy_loggia", "stop_italy_vespa", "stop_italy_gelato"], roadside: []),
        Location(id: "france", name: "Франция", mapPos: CGPoint(x: 782, y: 118), sky: UIColor(hex: 0xBFE3F7),
                 ground: UIColor(hex: 0xC9C2E8), stopKinds: ["stop_france_metro", "stop_france_morris", "stop_france_bakery"], roadside: []),
        Location(id: "japan", name: "Япония", mapPos: CGPoint(x: 742, y: 286), sky: UIColor(hex: 0xCDEBFA),
                 ground: UIColor(hex: 0x6CC24A), stopKinds: ["stop_japan_shelter", "stop_japan_lantern", "stop_japan_torii"], roadside: []),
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
