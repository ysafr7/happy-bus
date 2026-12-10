import SpriteKit
import UIKit

/// Loads the PNG@2x/@3x sprites from the asset catalog. Sizes in 1x points come from art.json,
/// which Tools/build_assets.swift writes next to the images.
enum Art {
    private static var cache: [String: SKTexture] = [:]

    static let sizes: [String: CGSize] = {
        guard let url = Bundle.main.url(forResource: "art", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: [Double]] else {
            assertionFailure("art.json is missing from the bundle")
            return [:]
        }
        return raw.compactMapValues { $0.count == 2 ? CGSize(width: $0[0], height: $0[1]) : nil }
    }()

    static func size(_ name: String) -> CGSize {
        sizes[name] ?? texture(name).size()
    }

    static func texture(_ name: String) -> SKTexture {
        if let t = cache[name] { return t }
        let t = SKTexture(imageNamed: name)
        cache[name] = t
        return t
    }

    static func sprite(_ name: String, scale: CGFloat = 1) -> SKSpriteNode {
        let s = SKSpriteNode(texture: texture(name))
        let size = size(name)
        s.size = CGSize(width: size.width * scale, height: size.height * scale)
        return s
    }

    /// CGImage of an asset for drawing road chunks off the main thread (CGImage is immutable).
    static func cgImage(_ name: String) -> CGImage? {
        UIImage(named: name)?.cgImage
    }

    // MARK: - Pictures drawn in code (spec: the road note, counter icons)

    static let note: SKTexture = note(Palette.lavender)

    private static var noteCache: [UIColor: SKTexture] = [:]

    /// A note with a coloured head (the splash scene floats notes in several colours).
    static func note(_ color: UIColor) -> SKTexture {
        if let t = noteCache[color] { return t }
        let t = drawn(size: CGSize(width: 30, height: 36)) { ctx in
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 19, y: 27))
            path.addLine(to: CGPoint(x: 19, y: 5))
            path.addCurve(to: CGPoint(x: 27, y: 17), controlPoint1: CGPoint(x: 23, y: 7), controlPoint2: CGPoint(x: 30, y: 10))
            path.lineWidth = 3
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            Palette.plum.setStroke()
            path.stroke()
            ctx.cgContext.saveGState()
            ctx.cgContext.translateBy(x: 12, y: 27)
            ctx.cgContext.rotate(by: -0.35)
            let head = UIBezierPath(ovalIn: CGRect(x: -9, y: -6.5, width: 18, height: 13))
            color.setFill()
            head.fill()
            head.lineWidth = 3
            head.stroke()
            ctx.cgContext.restoreGState()
        }
        noteCache[color] = t
        return t
    }

    static let personIcon: SKTexture = drawn(size: CGSize(width: 26, height: 26)) { _ in
        let body = UIBezierPath()
        body.move(to: CGPoint(x: 3.5, y: 23.5))
        body.addQuadCurve(to: CGPoint(x: 13, y: 15), controlPoint: CGPoint(x: 4.5, y: 15))
        body.addQuadCurve(to: CGPoint(x: 22.5, y: 23.5), controlPoint: CGPoint(x: 21.5, y: 15))
        body.close()
        Palette.coral.setFill(); body.fill()
        Palette.plum.setStroke(); body.lineWidth = 2.2; body.stroke()
        let head = UIBezierPath(ovalIn: CGRect(x: 7.5, y: 2.5, width: 11, height: 11))
        Palette.yellow.setFill(); head.fill()
        head.lineWidth = 2.2; head.stroke()
    }

    private static func drawn(size: CGSize, _ draw: (UIGraphicsImageRendererContext) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: size, format: format).image(actions: draw)
        return SKTexture(image: image)
    }
}
