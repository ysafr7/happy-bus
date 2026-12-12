import SpriteKit
import UIKit

/// The background, attached to the camera (design "Happy Bus: уровни по локациям").
///
/// Village: sky, a plain round sun, drifting clouds and two layers of hills, each scrolling at its own
/// fraction of the camera speed.
/// Every other place: its sky and earth colours, and its wide panorama (2244 × 390 with its own sun,
/// clouds and landmarks), drawn 50 points high. Over the whole route the panorama slides once from right
/// to left, so its landmarks pass by slowly behind the road.
final class Parallax: SKNode {
    private struct Layer {
        let tiles: [SKSpriteNode]
        let speed: CGFloat
        let drift: CGFloat
    }

    private var layers: [Layer] = []
    private let sun = SKShapeNode(circleOfRadius: 30)
    private var panorama: SKSpriteNode?
    private var ground: SKSpriteNode?
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled

    /// Camera centre x at the start and at the end of the route; the panorama moves between them.
    var cameraRange: ClosedRange<CGFloat> = 0...1

    init(location: Location = .current) {
        super.init()
        let sky = SKSpriteNode(color: location.sky, size: CGSize(width: 2000, height: 500))
        sky.zPosition = Z.sky - 1
        addChild(sky)

        if let name = location.panorama {
            // Earth below the panorama, with an ink line on its top (390 − 264 points above the bottom).
            let earth = SKSpriteNode(color: location.ground, size: CGSize(width: 2000, height: 126))
            earth.anchorPoint = CGPoint(x: 0.5, y: 1)
            earth.position = CGPoint(x: 0, y: 126 - 195)
            earth.zPosition = Z.farHills
            let line = SKSpriteNode(color: Palette.plum, size: CGSize(width: 2000, height: 3))
            line.zPosition = 0.1
            earth.addChild(line)
            addChild(earth)
            ground = earth
            let p = Art.sprite(name)
            p.anchorPoint = CGPoint(x: 0, y: 1)
            p.zPosition = Z.farHills + 0.5
            addChild(p)
            panorama = p
            return
        }

        sun.fillColor = UIColor(hex: 0xFFE27A)
        sun.strokeColor = Palette.plum
        sun.lineWidth = 4
        sun.zPosition = Z.sky + 0.5
        addChild(sun)
        let spec: [(String, CGFloat, CGFloat, CGFloat)] = [
            ("bg1_clouds", 0.08, 6, Z.clouds),
            ("bg2_far_hills", 0.2, 0, Z.farHills),
            ("bg3_near_hills", 0.45, 0, Z.nearHills),
        ]
        for (name, speed, drift, z) in spec {
            let tiles = (0..<2).map { _ -> SKSpriteNode in
                let s = Art.sprite(name)
                s.anchorPoint = CGPoint(x: 0, y: 0.5)
                s.zPosition = z
                addChild(s)
                return s
            }
            layers.append(Layer(tiles: tiles, speed: speed, drift: drift))
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    func update(cameraX: CGFloat, time: CGFloat, width: CGFloat) {
        if let panorama {
            // The design's placement: landmarks (x 700…1544 of the picture) start at 74% of the screen
            // and end left of the finish station.
            let span = cameraRange.upperBound - cameraRange.lowerBound
            let u = span > 0 ? clamp((cameraX - cameraRange.lowerBound) / span, 0, 1) : 0
            let s0 = width * 0.74, s1 = min(width - 560 - 844, -844 * 0.25)
            panorama.position = CGPoint(x: -width / 2 + s0 + (s1 - s0) * u - 700, y: 195 + 50)
            return
        }
        sun.position = CGPoint(x: -width / 2 + width * 0.62, y: 195 - 62)
        for layer in layers {
            let drift = reduceMotion ? 0 : time * layer.drift
            let offset = -positiveMod(cameraX * layer.speed + drift, 1024)
            for (k, tile) in layer.tiles.enumerated() {
                tile.position = CGPoint(x: -width / 2 + offset + CGFloat(k) * 1024, y: 0)
            }
        }
    }
}
