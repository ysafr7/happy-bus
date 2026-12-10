import CoreGraphics
import Foundation

/// The endless road profile. `height(x)` is the road's centre line in scene points (y up):
/// the asphalt band spans height ± 15 and the wheels touch the road at height − 4.
///
/// Hills are the spec's sum of sines. The first ~700 points are flat, then the hills grow over
/// the next 800. Around every stop the road is flattened into a level hollow so the bus can stand still.
/// Thread-safe: road chunks are drawn on a background queue.
final class Terrain {
    static let baseLine: CGFloat = 135
    static let flatInner: CGFloat = 60
    static let flatOuter: CGFloat = 230

    private var centers: [Int: CGFloat] = [:]
    private let lock = NSLock()

    func waves(_ x: CGFloat) -> CGFloat {
        38 * sin(2 * .pi * x / 1000) + 16 * sin(2 * .pi * x / 470 + 1) + 6 * sin(2 * .pi * x / 280 + 2)
    }

    func amplitude(_ x: CGFloat) -> CGFloat { smoothstep((x - 700) / 800) }

    /// Hills without the stop hollows.
    func base(_ x: CGFloat) -> CGFloat { Self.baseLine - amplitude(x) * waves(x) }

    /// Centre of stop `i` (i ≥ 1): the lowest point of the road within ±300 of i × 1150.
    func stopCenter(_ i: Int) -> CGFloat {
        lock.lock(); defer { lock.unlock() }
        if let c = centers[i] { return c }
        let mid = CGFloat(i) * Tuning.stopSpacing
        var best = mid, bestY = CGFloat.greatestFiniteMagnitude
        var x = mid - 300
        while x <= mid + 300 {
            let y = base(x)
            if y < bestY { bestY = y; best = x }
            x += 4
        }
        centers[i] = best
        return best
    }

    func height(_ x: CGFloat) -> CGFloat {
        var h = base(x)
        let i0 = Int((x / Tuning.stopSpacing).rounded())
        for i in max(1, i0 - 1)...max(1, i0 + 1) {
            let c = stopCenter(i)
            let d = abs(x - c)
            guard d < Self.flatOuter else { continue }
            let w = d <= Self.flatInner ? 1 : smoothstep(1 - (d - Self.flatInner) / (Self.flatOuter - Self.flatInner))
            h += (base(c) - h) * w
        }
        return h
    }

    /// Road angle at x, in radians (positive = uphill to the right).
    func slope(_ x: CGFloat) -> CGFloat {
        atan2(height(x + 6) - height(x - 6), 12)
    }

    /// Indices of the stops whose centre lies in [from, to).
    func stops(from: CGFloat, to: CGFloat) -> [Int] {
        let first = max(1, Int(floor(from / Tuning.stopSpacing)) - 1)
        let last = max(1, Int(ceil(to / Tuning.stopSpacing)) + 1)
        return (first...last).filter { let c = stopCenter($0); return c >= from && c < to }
    }
}
