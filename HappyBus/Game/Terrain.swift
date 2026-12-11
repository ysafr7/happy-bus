import CoreGraphics
import Foundation

/// The endless road profile. `height(x)` is the road's centre line in scene points (y up):
/// the asphalt band spans height ± 15 and the wheels touch the road at height − 4.
///
/// Hills are the spec's sum of sines. The road is flat at the start station, the hills grow after it
/// and fade out again before the finish station. Around each of the 3 stops the road is flattened
/// into a level hollow so the bus can stand still.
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

    func amplitude(_ x: CGFloat) -> CGFloat {
        smoothstep((x - (Level.startX + 640)) / 420) * smoothstep((Level.finishX - 120 - x) / 420)
    }

    /// Hills without the stop hollows.
    func base(_ x: CGFloat) -> CGFloat { Self.baseLine - amplitude(x) * waves(x) }

    /// Centre of stop `i`: the lowest point of the road within ±250 of its planned place
    /// (stops stay at least 1950 points apart, so their level hollows never overlap).
    func stopCenter(_ i: Int) -> CGFloat {
        lock.lock(); defer { lock.unlock() }
        if let c = centers[i] { return c }
        let mid = Level.stopPlace(i)
        var best = mid, bestY = CGFloat.greatestFiniteMagnitude
        var x = mid - 250
        while x <= mid + 250 {
            let y = base(x)
            if y < bestY { bestY = y; best = x }
            x += 4
        }
        centers[i] = best
        return best
    }

    func height(_ x: CGFloat) -> CGFloat {
        var h = base(x)
        let i0 = Int(((x - Level.stopPlace(1)) / Tuning.stopSpacing).rounded()) + 1
        for i in max(1, i0 - 1)...max(1, i0 + 1) where i <= Level.stopCount {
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
        (1...Level.stopCount).filter { let c = stopCenter($0); return c >= from && c < to }
    }
}
