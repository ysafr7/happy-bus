import SpriteKit
import UIKit

/// Sound settings for the parent (design "Экран настроек игры"). The screen is the side window of a big bus:
/// in the window three sliders (music, coins = collected notes, effects), each a road with a little bus
/// for the knob; in the front window a gear; under it a switch that turns all sound off, and the headlamp
/// goes dark with it. Moving a slider turns the sound back on. Everything is kept in `AudioSettings`.
///
/// Laid out in the design's 844×390 frame (y down) inside `stage`, centred and scaled down only on
/// screens narrower than 844 points (iPad).
final class SettingsScene: SKScene, SafeAreaScene {
    var safeInsets: UIEdgeInsets = .zero { didSet { if isSetUp { layout() } } }
    var onBack: (() -> Void)?

    private struct Row {
        let channel: AudioSettings.Channel
        let color: UIColor
        let icon: String
        var tile = SKShapeNode()
        var silent = SKSpriteNode()
        var fill = SKSpriteNode()
        var stripe = SKSpriteNode()
        var thumb = SKNode()
        var top: CGFloat = 0
    }

    private let stage = SKNode()
    private let back = SKNode()
    private var rows: [Row] = [
        Row(channel: .music, color: UIColor(hex: 0xFF7D9C), icon: "settings_icon_music"),
        Row(channel: .coins, color: UIColor(hex: 0xFFB52E), icon: "settings_icon_coins"),
        Row(channel: .effects, color: UIColor(hex: 0x4FD1A5), icon: "settings_icon_effects"),
    ]
    private let lampOn = Art.sprite("settings_lamp_on")
    private let lampOff = Art.sprite("settings_lamp_off")
    private let switchFace = SKShapeNode()
    private let knob = SKShapeNode(circleOfRadius: 25)
    private let speakerOn = Art.sprite("settings_speaker_on")
    private let speakerOff = Art.sprite("settings_speaker_off")

    private var k: CGFloat = 1
    private var dragging: Int?
    private var isSetUp = false
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled

    private static let grey = UIColor(hex: 0x9AA6BD)
    private static let switchRect = CGRect(x: 634, y: 170, width: 152, height: 72)
    /// Slider track in the design: x 222…596, 40 tall, 10 below the row's top.
    private static let trackX: CGFloat = 222, trackW: CGFloat = 374

    /// Design point (x right, y down) in stage space.
    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: 390 - y) }

    @discardableResult
    private func place(_ name: String, _ x: CGFloat, _ y: CGFloat, z: CGFloat, in parent: SKNode? = nil) -> SKSpriteNode {
        let s = Art.sprite(name)
        s.anchorPoint = CGPoint(x: 0, y: 1)
        s.position = pt(x, y)
        s.zPosition = z
        (parent ?? stage).addChild(s)
        return s
    }

    // MARK: Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        backgroundColor = UIColor(hex: 0x8ED4F2)
        addChild(stage)
        place("settings_bg", -300, 0, z: 0)
        for lamp in [lampOn, lampOff] {
            lamp.anchorPoint = CGPoint(x: 0, y: 1)
            lamp.position = pt(740, 240)
            lamp.zPosition = 2
            stage.addChild(lamp)
        }
        for i in rows.indices { buildRow(i) }
        buildSwitch()
        buildBack()
        isSetUp = true
        layout()
        refresh(animated: false)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if isSetUp { layout() }
    }

    /// The bus spans design x 112…839 (tail lamp to mirror). It is scaled down only if it would not fit
    /// between the back button (plus a 16-point gap) and the right edge.
    private static let busSpan: (CGFloat, CGFloat) = (112, 839)

    private func layout() {
        // The standard back button, top left, as in the garage and on the map.
        let left = max(safeInsets.left, 12), right = max(safeInsets.right, 8)
        back.position = CGPoint(x: left + 28, y: size.height - max(safeInsets.top, 6) - 32)
        let minX = back.position.x + 24 + 16
        let maxX = size.width - right
        let span = Self.busSpan.1 - Self.busSpan.0
        k = min(1, (maxX - minX) / span)
        let centred = (size.width - 844 * k) / 2
        // Keep the design's centring when it already leaves the gap; otherwise move right just enough.
        let x = max(centred, minX - Self.busSpan.0 * k)
        stage.setScale(k)
        stage.position = CGPoint(x: min(x, maxX - Self.busSpan.1 * k), y: 0)
    }

    private func buildRow(_ i: Int) {
        var r = rows[i]
        // Three 60-point rows spread over 58…258 (flex "space-around").
        r.top = 58 + 10 / 3 + CGFloat(i) * (60 + 20 / 3)
        let mid = r.top + 30

        r.tile = SKShapeNode(rect: CGRect(x: -28, y: -28, width: 56, height: 56), cornerRadius: 18)
        r.tile.strokeColor = .clear
        r.tile.position = pt(184, mid)
        r.tile.zPosition = 3
        stage.addChild(r.tile)
        let icon = Art.sprite(r.icon)
        icon.zPosition = 1
        r.tile.addChild(icon)
        r.silent = Art.sprite("settings_icon_silent")
        r.silent.zPosition = 2
        r.tile.addChild(r.silent)

        // The road: a rounded track, the coloured part up to the bus, white dashes on top.
        let crop = SKCropNode()
        let shape = CGPath(roundedRect: CGRect(x: 0, y: 0, width: Self.trackW, height: 40), cornerWidth: 14, cornerHeight: 14, transform: nil)
        let mask = SKShapeNode(path: shape)
        mask.fillColor = .white
        mask.strokeColor = .clear
        crop.maskNode = mask
        crop.position = pt(Self.trackX, r.top + 50)
        crop.zPosition = 3
        stage.addChild(crop)
        let base = SKSpriteNode(color: UIColor(hex: 0x55648A), size: CGSize(width: Self.trackW, height: 40))
        base.anchorPoint = .zero
        crop.addChild(base)
        r.fill = SKSpriteNode(color: r.color, size: CGSize(width: 10, height: 40))
        r.fill.anchorPoint = .zero
        r.fill.zPosition = 1
        crop.addChild(r.fill)
        let line = CGMutablePath()
        line.move(to: CGPoint(x: 12, y: 20))
        line.addLine(to: CGPoint(x: 364, y: 20))
        let dashes = SKShapeNode(path: line.copy(dashingWithPhase: 0, lengths: [12, 13]))
        dashes.strokeColor = .white
        dashes.lineWidth = 4
        dashes.lineCap = .round
        dashes.zPosition = 2
        crop.addChild(dashes)

        // The knob: a little bus with a stripe in the row's colour.
        r.thumb.zPosition = 4
        stage.addChild(r.thumb)
        let body = Art.sprite("settings_thumb_body")
        body.anchorPoint = CGPoint(x: 0, y: 1)
        r.thumb.addChild(body)
        r.stripe = SKSpriteNode(color: r.color, size: CGSize(width: 48, height: 6))
        r.stripe.anchorPoint = CGPoint(x: 0, y: 1)
        r.stripe.position = CGPoint(x: 4, y: -24)
        r.stripe.zPosition = 1
        r.thumb.addChild(r.stripe)
        let top = Art.sprite("settings_thumb_top")
        top.anchorPoint = CGPoint(x: 0, y: 1)
        top.zPosition = 2
        r.thumb.addChild(top)
        rows[i] = r
    }

    private func buildSwitch() {
        let f = Self.switchRect.insetBy(dx: 2.5, dy: 2.5)
        switchFace.path = CGPath(roundedRect: CGRect(x: f.minX, y: 390 - f.maxY, width: f.width, height: f.height),
                                 cornerWidth: 33.5, cornerHeight: 33.5, transform: nil)
        switchFace.strokeColor = Palette.plum
        switchFace.lineWidth = 5
        switchFace.zPosition = 3
        stage.addChild(switchFace)
        knob.fillColor = .white
        knob.strokeColor = Palette.plum
        knob.lineWidth = 4
        knob.zPosition = 5
        stage.addChild(knob)
        for s in [speakerOn, speakerOff] {
            s.zPosition = 4
            stage.addChild(s)
        }
    }

    /// The same round back button as in the garage and on the map.
    private func buildBack() {
        let r: CGFloat = 24
        let shadow = SKShapeNode(circleOfRadius: r)
        shadow.fillColor = Palette.plum
        shadow.strokeColor = .clear
        shadow.position.y = -5
        let circle = SKShapeNode(circleOfRadius: r)
        circle.fillColor = Palette.paper
        circle.strokeColor = Palette.plum
        circle.lineWidth = 4
        let p = CGMutablePath()
        p.addLines(between: [CGPoint(x: 5, y: 10), CGPoint(x: -5, y: 0), CGPoint(x: 5, y: -10)])
        let arrow = SKShapeNode(path: p)
        arrow.strokeColor = Palette.plum
        arrow.lineWidth = 5
        arrow.lineCap = .round
        arrow.lineJoin = .round
        for n in [shadow, circle, arrow] { back.addChild(n) }
        back.zPosition = 10
        addChild(back)
    }

    // MARK: State

    private func refresh(animated: Bool) {
        let muted = AudioSettings.muted
        for r in rows {
            let v = AudioSettings.volume(r.channel)
            let busX = (CGFloat(v) * 3.18).rounded()
            let color = muted ? Self.grey : r.color
            r.tile.fillColor = color
            r.fill.color = color
            r.stripe.color = color
            r.silent.isHidden = !(muted || v == 0)
            r.fill.size.width = busX + 28
            r.thumb.position = pt(Self.trackX + busX, r.top + 6)
        }
        lampOn.isHidden = muted
        lampOff.isHidden = !muted
        switchFace.fillColor = muted ? UIColor(hex: 0xFF7A75) : UIColor(hex: 0x5FD68B)
        speakerOn.isHidden = muted
        speakerOff.isHidden = !muted
        let inner = Self.switchRect.minX + 5
        let knobX = inner + (muted ? 4 : 84) + 27
        speakerOn.position = pt(inner + 20 + 22, 206)
        speakerOff.position = pt(inner + 78 + 22, 206)
        let target = pt(knobX, 206)
        knob.removeAllActions()
        if animated, !reduceMotion {
            let m = SKAction.move(to: target, duration: 0.18)
            m.timingMode = .easeOut
            knob.run(m)
        } else {
            knob.position = target
        }
    }

    // MARK: Touches

    /// Scene point to the design frame.
    private func design(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - stage.position.x) / k, y: 390 - p.y / k)
    }

    private func setValue(_ i: Int, designX x: CGFloat) {
        let raw = (x - Self.trackX - 28) / 3.18
        let v = Int((raw / 5).rounded()) * 5
        let clamped = max(0, min(100, v))
        let changed = clamped != AudioSettings.volume(rows[i].channel) || AudioSettings.muted
        guard changed else { return }
        AudioSettings.setVolume(rows[i].channel, clamped)
        if AudioSettings.muted { AudioSettings.muted = false }
        refresh(animated: true)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        if hypot(p.x - back.position.x, p.y - back.position.y) < 34 {
            back.run(.sequence([.moveBy(x: 0, y: -4, duration: 0.06), .moveBy(x: 0, y: 4, duration: 0.1)]))
            Sound.shared.play("pop", volume: 0.7)
            onBack?()
            return
        }
        let d = design(p)
        if Self.switchRect.insetBy(dx: -8, dy: -8).contains(d) {
            AudioSettings.muted.toggle()
            refresh(animated: true)
            Sound.shared.play("pop", volume: 0.7)
            return
        }
        for (i, r) in rows.enumerated() where d.y >= r.top - 4 && d.y <= r.top + 64
            && d.x >= Self.trackX - 12 && d.x <= Self.trackX + Self.trackW + 12 {
            dragging = i
            setValue(i, designX: d.x)
            return
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let i = dragging, let t = touches.first else { return }
        setValue(i, designX: design(t.location(in: self)).x)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let i = dragging else { return }
        dragging = nil
        // Let the parent hear the new level.
        switch rows[i].channel {
        case .coins: Sound.shared.play("note_c5")
        case .effects: Sound.shared.play("horn", volume: 0.8)
        case .music: break
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { dragging = nil }
}
