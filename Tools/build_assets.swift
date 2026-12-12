// Rasterizes Design/svg/*.svg into HappyBus/Resources/Assets.xcassets (@2x and @3x PNG),
// writes HappyBus/Resources/art.json with the 1x point size of every sprite,
// and composes the 1024×1024 app icon from the bus parts.
//
// Run from the repository root:  swift Tools/build_assets.swift
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let svgDir = root.appendingPathComponent("Design/svg")
let catalog = root.appendingPathComponent("HappyBus/Resources/Assets.xcassets")
let artJSON = root.appendingPathComponent("HappyBus/Resources/art.json")
let fm = FileManager.default

/// Sprites the game uses. Older drafts in Design/svg (passenger_*, prop_busstop) are skipped,
/// and the splash rays and the sun are drawn in code (a 1200×1200 texture would be far too large).
/// The wide panoramas bd_* (2244 points) get only an @2x image: @3x would take 31 MB of texture memory.
let skip: Set<String> = ["passenger_boy", "passenger_girl", "passenger_gran", "prop_busstop", "splash_rays",
                         "sun_face", "sun_face_blink", "sun_rays"]  // the sun is now a plain circle drawn in code

func loadSVG(_ name: String) -> NSImage {
    guard let img = NSImage(contentsOf: svgDir.appendingPathComponent(name + ".svg")) else {
        fatalError("cannot load \(name).svg")
    }
    return img
}

func bitmap(width: Int, height: Int, alpha: Bool) -> NSBitmapImageRep {
    NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                     bitsPerSample: 8, samplesPerPixel: alpha ? 4 : 3, hasAlpha: alpha, isPlanar: false,
                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
}

func render(_ rep: NSBitmapImageRep, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    ctx.imageInterpolation = .high
    NSGraphicsContext.current = ctx
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

func writePNG(_ rep: NSBitmapImageRep, to url: URL) {
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

func writeJSON(_ object: Any, to url: URL) {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    try! data.write(to: url)
}

try? fm.createDirectory(at: catalog, withIntermediateDirectories: true)
writeJSON(["info": ["author": "xcode", "version": 1]], to: catalog.appendingPathComponent("Contents.json"))

var sizes: [String: [Int]] = [:]
let names = try! fm.contentsOfDirectory(atPath: svgDir.path)
    .filter { $0.hasSuffix(".svg") }
    .map { String($0.dropLast(4)) }
    .filter { !skip.contains($0) }
    .sorted()

for name in names {
    let img = loadSVG(name)
    let w = Int(img.size.width.rounded()), h = Int(img.size.height.rounded())
    sizes[name] = [w, h]
    let set = catalog.appendingPathComponent(name + ".imageset")
    try? fm.removeItem(at: set)
    try! fm.createDirectory(at: set, withIntermediateDirectories: true)
    var images: [[String: String]] = [["idiom": "universal", "scale": "1x"]]
    for scale in name.hasPrefix("bd_") ? [2] : [2, 3] {
        let rep = bitmap(width: w * scale, height: h * scale, alpha: true)
        render(rep) { img.draw(in: NSRect(x: 0, y: 0, width: w * scale, height: h * scale)) }
        let file = "\(name)@\(scale)x.png"
        writePNG(rep, to: set.appendingPathComponent(file))
        images.append(["idiom": "universal", "scale": "\(scale)x", "filename": file])
    }
    writeJSON(["images": images, "info": ["author": "xcode", "version": 1]],
              to: set.appendingPathComponent("Contents.json"))
    print("✓ \(name) \(w)×\(h)")
}
writeJSON(sizes, to: artJSON)

// MARK: - App icon: the yellow bus on sky and hills.
do {
    let px = 1024
    let rep = bitmap(width: px, height: px, alpha: true)
    let sky = loadSVG("bg0_sky"), hills = loadSVG("bg3_near_hills")
    let body = loadSVG("body_yellow"), wheel = loadSVG("wheel"), driver = loadSVG("driver")
    let girl = loadSVG("girl_seat"), bear = loadSVG("bear_seat"), puppy = loadSVG("puppy_seat")
    render(rep) {
        // Background: sky crop and near hills, scaled to fill the square.
        sky.draw(in: NSRect(x: -700, y: 0, width: 1024 * 1024 / 390.0, height: 1024))
        hills.draw(in: NSRect(x: -500, y: -140, width: 1024 * 1024 / 390.0, height: 1024))
        // The bus in its own 320×200 y-down space, scaled 2.9× and centred.
        let s: CGFloat = 2.9
        let ox = (1024 - 320 * s) / 2, oy: CGFloat = 128
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: ox + x * s, y: oy + (200 - y - h) * s, width: w * s, height: h * s)
        }
        body.draw(in: r(0, 0, 320, 200))
        for (img, x) in [(girl, 30.0), (bear, 84.0), (puppy, 190.0)] { img.draw(in: r(x, 46, 48, 52)) }
        driver.draw(in: r(250, 46, 52, 52))
        for wx in [82.0, 244.0] { wheel.draw(in: r(wx - 32, 160 - 32, 64, 64)) }
    }
    // App icons must be opaque: flatten into an RGB bitmap without alpha.
    let flat = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    flat.draw(rep.cgImage!, in: CGRect(x: 0, y: 0, width: px, height: px))
    let set = catalog.appendingPathComponent("AppIcon.appiconset")
    try? fm.removeItem(at: set)
    try! fm.createDirectory(at: set, withIntermediateDirectories: true)
    writePNG(NSBitmapImageRep(cgImage: flat.makeImage()!), to: set.appendingPathComponent("AppIcon.png"))
    writeJSON(["images": [["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "AppIcon.png"]],
               "info": ["author": "xcode", "version": 1]],
              to: set.appendingPathComponent("Contents.json"))
    print("✓ AppIcon 1024×1024")
}

// MARK: - iOS launch screen: a static picture (logo over the bus) on a sky-coloured background.
do {
    let logo = loadSVG("logo_happybus"), body = loadSVG("body_yellow"), wheel = loadSVG("wheel"), driver = loadSVG("driver")
    let doorL = loadSVG("door_left_yellow"), doorR = loadSVG("door_right_yellow")
    let w: CGFloat = 340, h: CGFloat = 270
    let set = catalog.appendingPathComponent("LaunchLogo.imageset")
    try? fm.removeItem(at: set)
    try! fm.createDirectory(at: set, withIntermediateDirectories: true)
    var images: [[String: String]] = [["idiom": "universal", "scale": "1x"]]
    for scale in [2, 3] {
        let rep = bitmap(width: Int(w) * scale, height: Int(h) * scale, alpha: true)
        render(rep) {
            let k = CGFloat(scale)
            logo.draw(in: NSRect(x: 0, y: (h - 111) * k, width: w * k, height: 111 * k))
            // Bus at 0.7 scale, centred under the logo (320×200 y-down design space).
            let s: CGFloat = 0.7, ox = (w - 320 * s) / 2, oy: CGFloat = 4
            func r(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ bh: CGFloat) -> NSRect {
                NSRect(x: (ox + x * s) * k, y: (oy + (200 - y - bh) * s) * k, width: bw * s * k, height: bh * s * k)
            }
            body.draw(in: r(0, 0, 320, 200))
            driver.draw(in: r(250, 46, 52, 52))
            doorL.draw(in: r(140, 46, 21, 110))
            doorR.draw(in: r(160, 46, 21, 110))
            for wx in [82.0, 244.0] { wheel.draw(in: r(wx - 32, 160 - 32, 64, 64)) }
        }
        let file = "LaunchLogo@\(scale)x.png"
        writePNG(rep, to: set.appendingPathComponent(file))
        images.append(["idiom": "universal", "scale": "\(scale)x", "filename": file])
    }
    writeJSON(["images": images, "info": ["author": "xcode", "version": 1]], to: set.appendingPathComponent("Contents.json"))

    let color = catalog.appendingPathComponent("LaunchBackground.colorset")
    try? fm.createDirectory(at: color, withIntermediateDirectories: true)
    writeJSON(["colors": [["idiom": "universal", "color": ["color-space": "srgb", "components":
                ["red": "0x8F", "green": "0xD3", "blue": "0xF4", "alpha": "1.000"]]]],
               "info": ["author": "xcode", "version": 1]], to: color.appendingPathComponent("Contents.json"))
    print("✓ LaunchLogo, LaunchBackground")
}
