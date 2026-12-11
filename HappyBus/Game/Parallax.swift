import SpriteKit
import UIKit

/// Four background layers attached to the camera. Each scrolls at its own fraction of the camera speed.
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

    override init() {
        super.init()
        let spec: [(String, CGFloat, CGFloat, CGFloat)] = [
            ("bg0_sky", 0, 0, Z.sky),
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
        sun.zPosition = Z.sky + 0.5
        sun.setScale(0.8)
        sun.addChild(sunRays)
        sun.addChild(sunFace)
        addChild(sun)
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
        for layer in layers {
            let drift = reduceMotion ? 0 : time * layer.drift
            let offset = -positiveMod(cameraX * layer.speed + drift, 1024)
            for (k, tile) in layer.tiles.enumerated() {
                tile.position = CGPoint(x: -width / 2 + offset + CGFloat(k) * 1024, y: 0)
            }
        }
    }
}
