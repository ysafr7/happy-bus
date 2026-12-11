import SpriteKit

/// The three road textures, loaded once so chunks can be drawn on a background queue.
struct RoadTiles {
    let ground: CGImage
    let asphalt: CGImage
    let grass: CGImage

    init?() {
        guard let g = Art.cgImage("ground_fill"), let a = Art.cgImage("road_asphalt"),
              let e = Art.cgImage("road_grass_edge") else { return nil }
        ground = g; asphalt = a; grass = e
    }
}

/// One 1024-point piece of road: its picture, its physics line, the small props on it,
/// plus the stops and notes that fall inside it.
final class RoadChunk {
    static let width = Tuning.chunkWidth
    static let tileWidth: CGFloat = 208

    let index: Int
    let node = SKNode()
    var x0: CGFloat { CGFloat(index) * Self.width }
    var notes: [Int: SKSpriteNode] = [:]
    var stopNodes: [StopNode] = []

    init(index: Int, terrain: Terrain) {
        self.index = index
        node.position = CGPoint(x: x0, y: 0)
        addPhysics(terrain)
        addProps(terrain)
    }

    // MARK: Physics

    private func addPhysics(_ terrain: Terrain) {
        // Points every 8 world points, overlapping neighbours by one segment on each side.
        // Both chunks use the same world x values, so the seam has no bump.
        let path = CGMutablePath()
        var x: CGFloat = -8
        path.move(to: CGPoint(x: x, y: terrain.height(x0 + x) - 4))
        while x < Self.width + 8 {
            x += 8
            path.addLine(to: CGPoint(x: x, y: terrain.height(x0 + x) - 4))
        }
        let edge = SKNode()
        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = 1
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.road
        edge.physicsBody = body
        node.addChild(edge)
    }

    // MARK: Props: stones, flowers, bushes on the road's top edge

    private func addProps(_ terrain: Terrain) {
        let slot: CGFloat = 170
        let first = Int(floor(x0 / slot)) - 1, last = Int(ceil((x0 + Self.width) / slot))
        let nearStops = terrain.stops(from: x0 - 400, to: x0 + Self.width + 400).map { terrain.stopCenter($0) }
        for i in first...last {
            let h = noise(Double(i))
            let name: String
            if h < 0.25 { name = "prop_flower" } else if h < 0.45 { name = "prop_stone" } else if h < 0.6 { name = "prop_bush" } else { continue }
            let wx = CGFloat(i) * slot + noise(Double(i + 7)) * 60
            guard wx >= x0, wx < x0 + Self.width else { continue }
            // Keep the station areas clear.
            guard wx > Level.startX + 680, wx < Level.finishX - 60 else { continue }
            if nearStops.contains(where: { abs(wx - $0) < 120 }) { continue }
            let s = Art.sprite(name)
            s.anchorPoint = CGPoint(x: 0.5, y: 0)
            s.position = CGPoint(x: wx - x0, y: terrain.height(wx) + 13)
            s.zRotation = terrain.slope(wx) * 0.6
            s.zPosition = Z.props
            node.addChild(s)
        }
    }

    // MARK: Picture

    func setSurface(_ image: CGImage, size: CGSize) {
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        let sprite = SKSpriteNode(texture: texture, size: size)
        sprite.anchorPoint = .zero
        sprite.zPosition = Z.road
        node.addChild(sprite)
    }

    /// Draws ground, grass edge and asphalt for chunk `index`. Safe to call off the main thread.
    static func renderSurface(index: Int, terrain: Terrain, tiles: RoadTiles, scale: CGFloat) -> (CGImage, CGSize)? {
        let x0 = CGFloat(index) * width
        let w = width + 2  // 2 points of overlap hide the seam
        var maxH: CGFloat = 0
        var x: CGFloat = 0
        while x <= w { maxH = max(maxH, terrain.height(x0 + x)); x += 4 }
        let h = ceil(maxH + 34)
        guard let ctx = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.interpolationQuality = .high

        // Ground: the tiled earth pattern under the road. Chunks start at multiples of 256, so the tiling is seamless.
        let ground = CGMutablePath()
        ground.move(to: .zero)
        x = 0
        while x <= w { ground.addLine(to: CGPoint(x: x, y: terrain.height(x0 + x) - 14)); x += 4 }
        ground.addLine(to: CGPoint(x: w, y: 0))
        ground.closeSubpath()
        ctx.saveGState()
        ctx.addPath(ground)
        ctx.clip()
        ctx.draw(tiles.ground, in: CGRect(x: 0, y: 0, width: 256, height: 256), byTiling: true)
        ctx.restoreGState()

        // Grass edge, then asphalt: thin sheared strips that follow the curve.
        drawStrip(ctx, tiles.grass, x0: x0, width: w, terrain: terrain, bottom: 12, height: 20)
        drawStrip(ctx, tiles.asphalt, x0: x0, width: w, terrain: terrain, bottom: -15, height: 30)

        guard let image = ctx.makeImage() else { return nil }
        return (image, CGSize(width: w, height: h))
    }

    private static func drawStrip(_ ctx: CGContext, _ tile: CGImage, x0: CGFloat, width w: CGFloat,
                                  terrain: Terrain, bottom: CGFloat, height: CGFloat) {
        let step: CGFloat = 4
        var x: CGFloat = 0
        while x < w {
            let h1 = terrain.height(x0 + x), h2 = terrain.height(x0 + x + step)
            let u = positiveMod(x0 + x, tileWidth)
            ctx.saveGState()
            // Shear so the strip's top and bottom follow the road between x and x + step.
            ctx.concatenate(CGAffineTransform(a: 1, b: (h2 - h1) / step, c: 0, d: 1, tx: x, ty: h1))
            ctx.clip(to: CGRect(x: 0, y: bottom, width: step + 0.5, height: height))
            ctx.draw(tile, in: CGRect(x: -u, y: bottom, width: tileWidth, height: height))
            if u + step + 0.5 > tileWidth {
                ctx.draw(tile, in: CGRect(x: -u + tileWidth, y: bottom, width: tileWidth, height: height))
            }
            ctx.restoreGState()
            x += step
        }
    }
}

/// Road pictures drawn ahead of time (by the splash scene), so the game starts without drawing them.
final class SurfaceCache {
    static let shared = SurfaceCache()
    private var store: [Int: (CGImage, CGSize, CGFloat)] = [:]
    private let lock = NSLock()

    func put(_ index: Int, _ image: CGImage, _ size: CGSize, scale: CGFloat) {
        lock.lock(); defer { lock.unlock() }
        store[index] = (image, size, scale)
    }

    /// Returns and forgets the picture for `index` if it was drawn at the same scale.
    func take(_ index: Int, scale: CGFloat) -> (CGImage, CGSize)? {
        lock.lock(); defer { lock.unlock() }
        guard let e = store.removeValue(forKey: index), e.2 == scale else { return nil }
        return (e.0, e.1)
    }
}
