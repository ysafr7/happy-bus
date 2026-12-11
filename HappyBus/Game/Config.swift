import SpriteKit

/// Gameplay numbers from the spec. Distances are in scene points, speeds in points per second.
enum Tuning {
    static let sceneHeight: CGFloat = 390
    static let busScale: CGFloat = 0.6

    // Driving
    static let maxSpeed: CGFloat = 240
    static let reverseSpeed: CGFloat = 80
    static let acceleration: CGFloat = 260
    static let brakeDeceleration: CGFloat = 520
    static let idleDeceleration: CGFloat = 220
    static let reverseAcceleration: CGFloat = 160

    // Road
    static let chunkWidth: CGFloat = 1024
    static let stopSpacing: CGFloat = 2450

    // Stops
    static let assistDistance: CGFloat = 240
    static let boardingDistance: CGFloat = 45
    static let boardingMaxSpeed: CGFloat = 20
    static let passengerWalkSpeed: CGFloat = 110

    // Never lose
    static let tiltLimit: CGFloat = 12 * .pi / 180
    static let lyingAngle: CGFloat = 60 * .pi / 180
    static let recoverAfter: TimeInterval = 1

    /// The bus sits at 30% of the screen width from the left edge.
    static let busScreenFraction: CGFloat = 0.3
}

/// Draw order, back to front (the spec's z list).
enum Z {
    static let sky: CGFloat = -100
    static let clouds: CGFloat = -99
    static let farHills: CGFloat = -98
    static let nearHills: CGFloat = -97
    static let stops: CGFloat = 10
    static let road: CGFloat = 20
    static let props: CGFloat = 30
    static let passengers: CGFloat = 40
    static let notes: CGFloat = 45
    static let bus: CGFloat = 50
    static let wheels: CGFloat = 60
    static let hud: CGFloat = 100
    static let flyingNotes: CGFloat = 150
    static let overlay: CGFloat = 200
}

enum PhysicsCategory {
    static let road: UInt32 = 1 << 0
    static let chassis: UInt32 = 1 << 1
    static let wheel: UInt32 = 1 << 2
}

enum Palette {
    static let plum = UIColor(hex: 0x3A2E5C)
    static let sky = UIColor(hex: 0x8FD3F4)
    static let yellow = UIColor(hex: 0xFFC93C)
    static let coral = UIColor(hex: 0xFF6B5B)
    static let green = UIColor(hex: 0x6CC24A)
    static let forest = UIColor(hex: 0x3FA34D)
    static let lavender = UIColor(hex: 0xB79CED)
    static let paper = UIColor(hex: 0xFFF6E5)
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Small math helpers

func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }

func smoothstep(_ t: CGFloat) -> CGFloat {
    let x = clamp(t, 0, 1)
    return x * x * (3 - 2 * x)
}

/// Deterministic pseudo-random value in [0, 1) for a seed, the same function the web preview uses.
func noise(_ seed: Double) -> CGFloat {
    let h = sin(seed * 127.1) * 43758.5453
    return CGFloat(h - floor(h))
}

/// Wraps an angle into (-π, π].
func normalizedAngle(_ a: CGFloat) -> CGFloat {
    var x = a.truncatingRemainder(dividingBy: 2 * .pi)
    if x > .pi { x -= 2 * .pi }
    if x <= -.pi { x += 2 * .pi }
    return x
}

func approach(_ value: CGFloat, _ target: CGFloat, _ step: CGFloat) -> CGFloat {
    value < target ? min(value + step, target) : max(value - step, target)
}

func positiveMod(_ a: CGFloat, _ m: CGFloat) -> CGFloat {
    let r = a.truncatingRemainder(dividingBy: m)
    return r < 0 ? r + m : r
}

/// One route: start station → 7 stops → finish station (design: "Happy Bus: старт и финиш").
/// Tuned for about 2 minutes of play and up to 21 passengers (3 at each stop).
/// x values are world points along the road.
enum Level {
    static let startX: CGFloat = 60           // left edge of the start station
    static let stopKinds = ["stop_shelter", "stop_mushroom", "stop_farm", "stop_beach", "stop_sign",
                             "stop_mushroom", "stop_shelter"]
    /// Planned place of stop `i` (1...stopCount); the terrain moves it up to ±250 into the nearest dip.
    static func stopPlace(_ i: Int) -> CGFloat { startX + 900 + CGFloat(i - 1) * Tuning.stopSpacing }
    /// Left edge of the finish station: 830 points after the last stop.
    static let finishX: CGFloat = startX + 900 + CGFloat(stopKinds.count - 1) * Tuning.stopSpacing + 830
    static var stopCount: Int { stopKinds.count }

    /// The bus starts under the station canopy with its rear wheel here, and can't back up past it.
    static let busStartRearWheel: CGFloat = startX + 296
    static let lightX: CGFloat = startX + 460
    static let barrierX: CGFloat = startX + 500
    static let startLineX: CGFloat = startX + 600

    static let archLeft: CGFloat = finishX + 238
    static let archRight: CGFloat = finishX + 448
    static let pillar: CGFloat = 18
    static var ribbonX: CGFloat { archLeft + pillar }
    /// Where the door stops at the finish platform.
    static var dockDoorX: CGFloat { finishX + (238 + 448) / 2 - 6 }
    /// The camera never shows anything right of this.
    static let worldRight: CGFloat = finishX + 520

    // Start sequence: red, yellow, green, then the barrier lifts.
    static let redTime: TimeInterval = 1.2
    static let yellowTime: TimeInterval = 2.4
    static let barrierLiftSpeed: CGFloat = 1.8
    /// Seconds a passenger takes to climb in through the door, and out of it at the finish
    /// (shorter, so 30 passengers get off in about 15 seconds).
    static let doorClimbTime: CGFloat = 0.75
    static let exitClimbTime: CGFloat = 0.45
}
