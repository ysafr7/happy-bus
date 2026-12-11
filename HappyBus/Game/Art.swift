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

    enum NoteShape: CaseIterable { case eighth, quarter, sixteenth, beamed }

    /// Colours for the notes on the road (game palette plus a sky blue).
    static let noteColors: [UIColor] = [Palette.lavender, Palette.coral, Palette.yellow, Palette.green, UIColor(hex: 0x5BA8E8)]

    private static var noteCache: [String: SKTexture] = [:]

    /// Point size of a note picture: the beamed pair is wider.
    static func noteSize(_ shape: NoteShape) -> CGSize {
        shape == .beamed ? CGSize(width: 44, height: 36) : CGSize(width: 30, height: 36)
    }

    /// A note with a coloured head (the splash scene floats notes in several colours).
    static func note(_ color: UIColor, shape: NoteShape = .eighth) -> SKTexture {
        let key = "\(color.hashValue)-\(shape)"
        if let t = noteCache[key] { return t }
        let t = drawn(size: noteSize(shape)) { ctx in
            let cg = ctx.cgContext
            Palette.plum.setStroke()
            func line(_ build: (UIBezierPath) -> Void) {
                let p = UIBezierPath()
                build(p)
                p.lineWidth = 3
                p.lineCapStyle = .round
                p.lineJoinStyle = .round
                p.stroke()
            }
            func head(at c: CGPoint) {
                cg.saveGState()
                cg.translateBy(x: c.x, y: c.y)
                cg.rotate(by: -0.35)
                let h = UIBezierPath(ovalIn: CGRect(x: -9, y: -6.5, width: 18, height: 13))
                color.setFill()
                h.fill()
                h.lineWidth = 3
                h.stroke()
                // The white shine on the head, as in the game design.
                UIColor.white.withAlphaComponent(0.8).setFill()
                UIBezierPath(ovalIn: CGRect(x: -6, y: -4, width: 6, height: 3.6)).fill()
                cg.restoreGState()
            }
            switch shape {
            case .eighth, .quarter, .sixteenth:
                line { p in
                    p.move(to: CGPoint(x: 19, y: 27))
                    p.addLine(to: CGPoint(x: 19, y: 5))
                }
                if shape != .quarter {
                    line { p in
                        p.move(to: CGPoint(x: 19, y: 5))
                        p.addCurve(to: CGPoint(x: 27, y: 17), controlPoint1: CGPoint(x: 23, y: 7), controlPoint2: CGPoint(x: 30, y: 10))
                    }
                }
                if shape == .sixteenth {
                    line { p in
                        p.move(to: CGPoint(x: 19, y: 11))
                        p.addCurve(to: CGPoint(x: 27, y: 23), controlPoint1: CGPoint(x: 23, y: 13), controlPoint2: CGPoint(x: 30, y: 16))
                    }
                }
                head(at: CGPoint(x: 12, y: 27))
            case .beamed:
                // Two eighth notes joined by a slanted beam.
                line { p in
                    p.move(to: CGPoint(x: 18, y: 27)); p.addLine(to: CGPoint(x: 18, y: 7))
                    p.move(to: CGPoint(x: 37, y: 23)); p.addLine(to: CGPoint(x: 37, y: 3))
                }
                let beam = UIBezierPath()
                beam.move(to: CGPoint(x: 18, y: 5)); beam.addLine(to: CGPoint(x: 37, y: 1))
                beam.addLine(to: CGPoint(x: 37, y: 7)); beam.addLine(to: CGPoint(x: 18, y: 11))
                beam.close()
                Palette.plum.setFill()
                beam.fill()
                beam.lineWidth = 2
                beam.lineJoinStyle = .round
                beam.stroke()
                head(at: CGPoint(x: 11, y: 27))
                head(at: CGPoint(x: 30, y: 23))
            }
        }
        noteCache[key] = t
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
