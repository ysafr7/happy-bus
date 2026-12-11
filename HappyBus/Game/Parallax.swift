import SpriteKit
import UIKit

/// Background layers attached to the camera: the place's sky colour, clouds and the smiling sun (or, at night,
/// stars and the moon), and the place's panorama. Each layer scrolls at its own fraction of the camera speed.
final class Parallax: SKNode {
    private struct Layer {
        let tiles: [SKSpriteNode]
        let speed: CGFloat
        let drift: CGFloat
    }

    private var layers: [Layer] = []
    /// The smiling sun hangs in the sky between the sky and the clouds: its rays turn, it bobs and blinks.
    private let sun = SKNode()
    private let sunRays = Art.sprite("sun_rays")
    private let sunFace = Art.sprite("sun_face")
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled

    /// The panorama: 844 × 390 pictures scaled down, every second one mirrored so the edges always meet.
    private var land: [SKSpriteNode] = []
    private let landScale: CGFloat = 0.85
    private let landSpeed: CGFloat = 0.25
    /// Height of the panorama's ground line (its road top, y 316 of 390) above the bottom of the screen.
    private let landBase: CGFloat = 120
    private let sky: SKSpriteNode
    private var night: SKSpriteNode?

    init(location: Location = .current) {
        sky = SKSpriteNode(color: location.sky, size: CGSize(width: 2000, height: 500))
        super.init()
        sky.zPosition = Z.sky - 1
        addChild(sky)
        let spec: [(String, CGFloat, CGFloat, CGFloat)] = location.night ? [] : [("bg1_clouds", 0.08, 6, Z.clouds)]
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
        for k in 0..<4 {
            let s = Art.sprite(location.land)
            s.anchorPoint = CGPoint(x: 0.5, y: 0)
            s.setScale(landScale)
            if k % 2 == 1 { s.xScale = -landScale }
            s.zPosition = Z.farHills
            addChild(s)
            land.append(s)
        }
        if location.night {
            let n = Art.sprite("sky_\(location.id)")
            n.anchorPoint = CGPoint(x: 0.5, y: 1)
            n.zPosition = Z.sky + 0.5
            addChild(n)
            night = n
        } else {
            sun.zPosition = Z.sky + 0.5
            sun.setScale(0.8)
            sun.addChild(sunRays)
            sun.addChild(sunFace)
            addChild(sun)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    func update(cameraX: CGFloat, time: CGFloat, width: CGFloat) {
        sun.position = CGPoint(x: -width / 2 + width * 0.62, y: 195 - 62)
        if !reduceMotion {
            sunRays.zRotation = -time * 0.14
            sunFace.position.y = -sin(time * 2) * 2
            let blink = time.truncatingRemainder(dividingBy: 3.6) < 0.15
            sunFace.texture = Art.texture(blink ? "sun_face_blink" : "sun_face")
        }
        let tile = 844 * landScale
        let landOffset = -positiveMod(cameraX * landSpeed, tile * 2)
        for (k, s) in land.enumerated() {
            s.position = CGPoint(x: -width / 2 + landOffset + (CGFloat(k) + 0.5) * tile,
                                 y: landBase - 195 - (390 - 316) * landScale)
        }
        if let night {
            night.position = CGPoint(x: 0, y: 195)
            night.setScale(max(1, width / 844))
        }
        for layer in layers {
            let drift = reduceMotion ? 0 : time * layer.drift
            let offset = -positiveMod(cameraX * layer.speed + drift, 1024)
            for (k, tile) in layer.tiles.enumerated() {
                tile.position = CGPoint(x: -width / 2 + offset + CGFloat(k) * 1024, y: 0)
            }
        }
    }
}
