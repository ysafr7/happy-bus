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
    static let stopSpacing: CGFloat = 1150

    // Stops
    static let assistDistance: CGFloat = 240
    static let boardingDistance: CGFloat = 45
    static let boardingMaxSpeed: CGFloat = 20
    static let passengerWalkSpeed: CGFloat = 80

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
