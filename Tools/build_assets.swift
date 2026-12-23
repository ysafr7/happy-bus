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

/// Sprites the game uses. Older drafts in Design/svg (passenger_*, prop_busstop) are skipped.
/// The wide panoramas bd_* (2244 points) and the settings background (1444) get only an @2x image:
/// @3x would take far too much texture memory.
let skip: Set<String> = ["passenger_boy", "passenger_girl", "passenger_gran", "prop_busstop",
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
    for scale in (name.hasPrefix("bd_") || name == "settings_bg") ? [2] : [2, 3] {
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

// MARK: - iOS launch screen: the bus stop of the loading scene (design variant 4 "Остановка"),
// doors closed, riders in the windows and three passengers waving at the stop.
// iOS shows this picture unscaled and centred on a sky-coloured background. It is the design's
// 844×390 frame with more sky and hills at the sides and more sky above and grass below,
// so that on a 390-point-tall phone it lines up with the first frame of SplashScene.
do {
    let W: CGFloat = 960, H: CGFloat = 510
    let ox = (W - 844) / 2, oy = (H - 390) / 2
    let set = catalog.appendingPathComponent("LaunchLogo.imageset")
    try? fm.removeItem(at: set)
    try! fm.createDirectory(at: set, withIntermediateDirectories: true)
    var images: [[String: String]] = [["idiom": "universal", "scale": "1x"]]
    func hex(_ v: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
    let plum = hex(0x3A2E5C)
    for scale in [2, 3] {
        let k = CGFloat(scale)
        let rep = bitmap(width: Int(W * k), height: Int(H * k), alpha: true)
        // Design frame (y down) to bitmap pixels (y up).
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: (ox + x) * k, y: (H - oy - y - h) * k, width: w * k, height: h * k)
        }
        func img(_ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            loadSVG(name).draw(in: r(x, y, w, h))
        }
        func box(_ rect: NSRect, _ fill: NSColor, stroke: CGFloat = 0, radius: CGFloat = 0) {
            let p = NSBezierPath(roundedRect: rect, xRadius: radius * k, yRadius: radius * k)
            fill.setFill(); p.fill()
            if stroke > 0 { plum.setStroke(); p.lineWidth = stroke * k; p.stroke() }
        }
        render(rep) {
            hex(0x8FD3F4).setFill(); NSRect(x: 0, y: 0, width: W * k, height: H * k).fill()
            img("sun_simple", 752, 22, 60, 60)
            img("cloud_puffy", 30, 26, 118, 66)
            img("cloud_small", 640, 96, 60, 43)
            for dx: CGFloat in [-1024, 0, 1024] { img("bg2_far_hills", -90 + dx, 0, 1024, 390) }
            for dx: CGFloat in [-1024, 0, 1024] { img("bg3_near_hills", -160 + dx, 14, 1024, 390) }
            let left = -ox - 10, width = W + 20
            box(r(left, 372, width, 20 + oy), hex(0x7DCF5A))
            box(r(left, 352, width, 38), hex(0x7A6E96), stroke: 4)
            var x = left + 12
            while x < left + width { box(r(x, 369, 20, 4), hex(0xFFF6E5), radius: 2); x += 40 }
            box(r(left, 340, width, 14), hex(0xE9E5F2), stroke: 3)
            img("logo_happybus", 422 - 225, 6, 450, 450 * 220 / 674)
            // The bus: 320×200 design space at (120, 211.75), scale 0.75; doors closed.
            let bx: CGFloat = 120, by: CGFloat = 352 - 187 * 0.75, s: CGFloat = 0.75
            func bus(_ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                img(name, bx + x * s, by + y * s, w * s, h * s)
            }
            bus("bus_ny_retro_body", 0, 0, 320, 200)
            bus("bus_ny_retro_passengers_demo", 0, 0, 320, 200)
            bus("bus_ny_retro_driver", 0, 0, 320, 200)
            bus("bus_ny_retro_door_left", 141, 47, 18, 108)
            bus("bus_ny_retro_door_right", 161, 47, 18, 108)
            bus("bus_ny_retro_wheel", 50, 128, 64, 64)
            bus("bus_ny_retro_wheel", 212, 128, 64, 64)
            img("stop_sign", 372, 214, 46, 128)
            for (i, n) in ["girl", "bunny", "gran"].enumerated() {
                img(n + "_wave", 446 + CGFloat(i) * 56, 344 - 86 * 0.9, 56 * 0.9, 86 * 0.9)
            }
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
