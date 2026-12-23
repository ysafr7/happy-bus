import SpriteKit

/// The road textures of a place, loaded once so chunks can be drawn on a background queue.
/// Green places: grass tiles under the road and a grass edge. Others: earth in a plain colour
/// (Kyiv: cobbles) up to just above the road, with an ink line on top (design "уровни по локациям").
struct RoadTiles {
    let ground: CGImage?
    let groundSize: CGFloat
    let groundColor: CGColor
    let asphalt: CGImage
    let grass: CGImage?

    init?(location: Location = .current) {
        guard let a = Art.cgImage("road_asphalt") else { return nil }
        asphalt = a
        ground = location.groundTile.flatMap { Art.cgImage($0) }
        groundSize = location.groundTile.map { Art.size($0).width } ?? 256
        groundColor = location.ground.cgColor
        grass = location.green ? Art.cgImage("road_grass_edge") : nil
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

    // MARK: Props: stones, flowers, bushes on the road's top edge, and the big roadside objects

    /// World x of the roadside slots: two in each gap between stops and one after the last stop.
    /// Slot k shows the place's roadside entry k mod 5, like the design's five slots.
    static let roadsideSlots: [CGFloat] = {
        var xs: [CGFloat] = []
        for i in 1..<Level.stopCount {
            xs.append(Level.stopPlace(i) + Tuning.stopSpacing / 3)
            xs.append(Level.stopPlace(i) + Tuning.stopSpacing * 2 / 3)
        }
        xs.append((Level.stopPlace(Level.stopCount) + Level.finishX) / 2)
        return xs
    }()

    private func addProps(_ terrain: Terrain) {
        let loc = Location.current
        var bigOnes: [CGFloat] = []
        if !loc.roadside.isEmpty {
            for (k, wx) in Self.roadsideSlots.enumerated() {
                guard let item = loc.roadside[k % loc.roadside.count] else { continue }
                bigOnes.append(wx)
                guard wx >= x0, wx < x0 + Self.width else { continue }
                let size = Art.size(item.name)
                let half = size.width * item.scale / 2
                let s = Art.sprite(item.name, scale: item.scale)
                s.anchorPoint = CGPoint(x: item.foot.x / size.width, y: 1 - item.foot.y / size.height)
                if item.flipped { s.xScale = -s.xScale }
                // Never let it float: stand on the lowest road point under its feet (the road in front hides
                // whatever sinks a little). Wheels and legs span about half the picture; those lean with the road.
                let reach = half * 0.55
                let left = terrain.height(wx - reach), right = terrain.height(wx + reach)
                var ground = min(left, right, terrain.height(wx))
                if item.leans {
                    s.zRotation = max(-0.3, min(0.3, atan2(right - left, 2 * reach)))
                    ground = min((left + right) / 2, terrain.height(wx))
                }
                s.position = CGPoint(x: wx - x0, y: ground + 12)
                s.zPosition = Z.stops + 1
                node.addChild(s)
            }
        }

        let slot: CGFloat = 170
        let first = Int(floor(x0 / slot)) - 1, last = Int(ceil((x0 + Self.width) / slot))
        let nearStops = terrain.stops(from: x0 - 400, to: x0 + Self.width + 400).map { terrain.stopCenter($0) }
        let village = loc.id == "village"
        for i in first...last {
            // The design's mix: flowers and bushes only in the village, stones everywhere.
            let h = noise(Double(i))
            let name: String
            if h < 0.25, village { name = "prop_flower" } else if h >= 0.25, h < 0.45 { name = "prop_stone" }
            else if h >= 0.45, h < 0.6, village { name = "prop_bush" } else { continue }
            let wx = CGFloat(i) * slot + noise(Double(i + 7)) * 60
            guard wx >= x0, wx < x0 + Self.width else { continue }
            // Keep the station areas, the stops and the big objects clear.
            guard wx > Level.startX + 680, wx < Level.finishX - 60 else { continue }
            if nearStops.contains(where: { abs(wx - $0) < 120 }) { continue }
            if bigOnes.contains(where: { abs(wx - $0) < 90 }) { continue }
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

        func groundPath(top: CGFloat) -> CGMutablePath {
            let p = CGMutablePath()
            p.move(to: .zero)
            var x: CGFloat = 0
            while x <= w { p.addLine(to: CGPoint(x: x, y: terrain.height(x0 + x) + top)); x += 4 }
            p.addLine(to: CGPoint(x: w, y: 0))
            p.closeSubpath()
            return p
        }
        // Chunks start at multiples of 1024, so tiles of 256 or 128 points repeat without a seam.
        if let grass = tiles.grass {
            // Green places: the grass pattern under the road, then the grass edge.
            ctx.saveGState()
            ctx.addPath(groundPath(top: -14))
            ctx.clip()
            if let g = tiles.ground {
                ctx.draw(g, in: CGRect(x: 0, y: 0, width: tiles.groundSize, height: tiles.groundSize), byTiling: true)
            }
            ctx.restoreGState()
            drawStrip(ctx, grass, x0: x0, width: w, terrain: terrain, bottom: 12, height: 20)
        } else {
            // Other places: earth up to 20 points above the road centre, with an ink line on top.
            ctx.saveGState()
            ctx.addPath(groundPath(top: 20))
            ctx.clip()
            if let g = tiles.ground {
                ctx.draw(g, in: CGRect(x: 0, y: 0, width: tiles.groundSize, height: tiles.groundSize), byTiling: true)
            } else {
                ctx.setFillColor(tiles.groundColor)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            }
            ctx.restoreGState()
            let line = CGMutablePath()
            var x: CGFloat = 0
            line.move(to: CGPoint(x: 0, y: terrain.height(x0) + 20))
            while x <= w { x += 4; line.addLine(to: CGPoint(x: x, y: terrain.height(x0 + x) + 20)) }
            ctx.addPath(line)
            ctx.setStrokeColor(Palette.plum.cgColor)
            ctx.setLineWidth(3)
            ctx.strokePath()
        }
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
    private var store: [String: (CGImage, CGSize, CGFloat)] = [:]
    private var location = ""
    private let lock = NSLock()

    func put(_ index: Int, _ image: CGImage, _ size: CGSize, scale: CGFloat, location: String) {
        lock.lock(); defer { lock.unlock() }
        store["\(location)#\(index)"] = (image, size, scale)
    }

    /// Returns and forgets the picture for `index` of `location` if it was drawn at the same scale.
    func take(_ index: Int, scale: CGFloat, location: String) -> (CGImage, CGSize)? {
        lock.lock(); defer { lock.unlock() }
        guard let e = store.removeValue(forKey: "\(location)#\(index)"), e.2 == scale else { return nil }
        return (e.0, e.1)
    }

    /// Draws the first road pieces of `location` in the background, so its level starts at once.
    /// `progress` is called on the main queue after each piece.
    func prerender(_ location: Location, scale: CGFloat, progress: (() -> Void)? = nil) {
        lock.lock()
        if self.location != location.id { store.removeAll(); self.location = location.id }
        let missing = Self.firstChunks.filter { store["\(location.id)#\($0)"] == nil }
        lock.unlock()
        for _ in 0..<(Self.firstChunks.count - missing.count) { DispatchQueue.main.async { progress?() } }
        guard !missing.isEmpty, let tiles = RoadTiles(location: location) else {
            for _ in missing { DispatchQueue.main.async { progress?() } }
            return
        }
        let terrain = Terrain()
        DispatchQueue.global(qos: .userInitiated).async {
            for i in missing {
                if let (image, size) = RoadChunk.renderSurface(index: i, terrain: terrain, tiles: tiles, scale: scale) {
                    self.put(i, image, size, scale: scale, location: location.id)
                }
                DispatchQueue.main.async { progress?() }
            }
        }
    }

    static let firstChunks = Array(-2...2)
}
