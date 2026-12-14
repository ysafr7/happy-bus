import SpriteKit

/// One bus to choose in the garage (design: "Happy Bus: выбор автобуса").
/// Every bus shares the same layout in a 320-wide design space (y down): wheels of radius 27 at x 82 and 244
/// with their centres at y = height − 40, and a two-leaf door between the wheels.
/// Ordinary buses are 320×200, double-deckers 320×270; the extra 70 points go up, so the wheels,
/// the door and the physics body stay where they are on every bus.
struct BusModel {
    let id: String
    let height: CGFloat
    let body: String
    let driver: String
    let doorLeft: String
    let doorRight: String
    let wheel: String
    /// Centre of the driver picture; the classic bus crops its driver to the cab window.
    let driverCenter: CGPoint
    let driverCrop: CGSize?
    let doorLeftCenter: CGPoint
    let doorRightCenter: CGPoint
    /// Centre of the door opening: a passenger climbing in shows there, between the body and the door leaves.
    let doorCenter: CGPoint
    /// Windows where passengers sit, in the order they fill up.
    let seats: [CGRect]
    /// Seats on an open deck: they are drawn behind the body, so the railing goes in front of the riders.
    let deckSeats: [CGRect]
    /// The classic yellow bus has a glass shine and a wiper on top.
    let classic: Bool

    /// How much taller than an ordinary bus it is.
    var lift: CGFloat { height - 200 }

    static let classicBus = BusModel(
        id: "classic", height: 200, body: "body_yellow", driver: "driver",
        doorLeft: "door_left_yellow", doorRight: "door_right_yellow", wheel: "wheel",
        driverCenter: CGPoint(x: 276, y: 72), driverCrop: CGSize(width: 52, height: 52),
        doorLeftCenter: CGPoint(x: 150.5, y: 101), doorRightCenter: CGPoint(x: 170.5, y: 101),
        doorCenter: CGPoint(x: 160, y: 99),
        seats: windows([30, 84, 190], y: 46), deckSeats: [], classic: true)

    /// A bus from the garage design. `doorY` is the top of the door leaves, `leafHeight` their height.
    private static func designed(_ id: String, height: CGFloat = 200, doorY: CGFloat? = nil, leafHeight: CGFloat = 108,
                                 seats: [CGRect]? = nil, deckSeats: [CGRect] = []) -> BusModel {
        let lift = height - 200
        let top = doorY ?? 47 + lift
        return BusModel(
            id: id, height: height, body: "bus_\(id)_body", driver: "bus_\(id)_driver",
            doorLeft: "bus_\(id)_door_left", doorRight: "bus_\(id)_door_right", wheel: "bus_\(id)_wheel",
            driverCenter: CGPoint(x: 160, y: height / 2), driverCrop: nil,
            doorLeftCenter: CGPoint(x: 150, y: top + leafHeight / 2),
            doorRightCenter: CGPoint(x: 170, y: top + leafHeight / 2),
            doorCenter: CGPoint(x: 160, y: 101 + lift),
            seats: seats ?? windows([30, 84, 190], y: 46 + lift), deckSeats: deckSeats, classic: false)
    }

    private static func windows(_ xs: [CGFloat], y: CGFloat, width: CGFloat = 48, height: CGFloat = 52) -> [CGRect] {
        xs.map { CGRect(x: $0, y: y, width: width, height: height) }
    }

    static let all: [BusModel] = [
        classicBus,
        designed("euro_coach"),
        designed("us_coach"),
        designed("open_top", height: 270,
                 deckSeats: windows([34, 86, 138], y: 6, width: 52, height: 56)),
        designed("ny_retro"),
        designed("safari"),
        designed("paris", doorY: 49, leafHeight: 106,
                 seats: [CGRect(x: 50, y: 50, width: 30, height: 48)] + windows([84, 190], y: 50, height: 48)),
        designed("tokyo"),
        designed("camper"),
        designed("london", height: 270,
                 seats: windows([30, 84, 192], y: 40) + [CGRect(x: 52, y: 116, width: 44, height: 52),
                                                         CGRect(x: 190, y: 116, width: 48, height: 52)]),
        designed("school", doorY: 45, leafHeight: 110, seats: windows([30, 84, 190], y: 46, height: 46)),
    ]

    static func named(_ id: String) -> BusModel? { all.first { $0.id == id } }

    /// The bus picked in the garage, remembered between launches.
    static var current: BusModel = named(UserDefaults.standard.string(forKey: "bus") ?? "") ?? classicBus
}

/// The picture of a bus built from its layers: body, passengers in the windows, driver, door leaves.
/// The game puts it on the physics chassis; the garage shows it on the turntable. Wheels are separate.
final class BusArt {
    let model: BusModel
    let s: CGFloat
    let node = SKNode()
    let driver: SKSpriteNode
    let doorLeft: SKSpriteNode
    let doorRight: SKSpriteNode
    let doorLeftHome: CGPoint
    let doorRightHome: CGPoint
    /// Passenger sprites, one per seat (window seats first, then deck seats).
    private(set) var seats: [SKSpriteNode] = []
    let doorCrop = SKCropNode()
    let doorPerson = SKSpriteNode()

    /// Converts a point of the design space (y down) into points around the bus centre.
    /// The centre is 60 design points above the wheel centres on every bus.
    func local(_ x: CGFloat, _ y: CGFloat) -> CGPoint { Self.local(model, s, x, y) }

    static func local(_ model: BusModel, _ s: CGFloat, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: (x - 160) * s, y: (100 + model.lift - y) * s)
    }

    init(_ model: BusModel, scale s: CGFloat) {
        self.model = model
        self.s = s
        driver = Art.sprite(model.driver, scale: s)
        doorLeft = Art.sprite(model.doorLeft, scale: s)
        doorRight = Art.sprite(model.doorRight, scale: s)
        doorLeftHome = Self.local(model, s, model.doorLeftCenter.x, model.doorLeftCenter.y)
        doorRightHome = Self.local(model, s, model.doorRightCenter.x, model.doorRightCenter.y)

        let body = Art.sprite(model.body, scale: s)
        body.position = local(160, model.height / 2)
        node.addChild(body)

        for (i, w) in (model.seats + model.deckSeats).enumerated() {
            let deck = i >= model.seats.count
            let crop = SKCropNode()
            crop.position = local(w.midX, w.midY)
            crop.zPosition = deck ? -1 : 1
            crop.maskNode = SKSpriteNode(color: .white, size: CGSize(width: w.width * s, height: w.height * s))
            let seat = SKSpriteNode(color: .clear, size: CGSize(width: 48 * s, height: 52 * s))
            // A passenger fills a 48×52 window; in a lower window they sit a little lower, on the deck they sit up.
            seat.userData = ["base": (w.height - 52) / 2 * s * (deck ? 1 : -1)]
            seat.isHidden = true
            crop.addChild(seat)
            node.addChild(crop)
            seats.append(seat)
        }

        if let c = model.driverCrop {
            let driverCrop = SKCropNode()
            driverCrop.position = local(model.driverCenter.x, model.driverCenter.y)
            driverCrop.zPosition = 1
            driverCrop.maskNode = SKSpriteNode(color: .white, size: CGSize(width: c.width * s, height: c.height * s))
            driverCrop.addChild(driver)
            node.addChild(driverCrop)
        } else {
            driver.position = local(model.driverCenter.x, model.driverCenter.y)
            driver.zPosition = 1
            node.addChild(driver)
        }

        if model.classic {
            let shine = Art.sprite("glass_shine", scale: s)
            shine.zPosition = 2
            node.addChild(shine)

            let wiper = Art.sprite("wiper", scale: s)
            wiper.anchorPoint = CGPoint(x: 0.5, y: 4.0 / 38.0)
            wiper.position = local(256, 95)
            wiper.zRotation = -80 * .pi / 180
            wiper.zPosition = 3
            node.addChild(wiper)
        }

        doorCrop.position = local(model.doorCenter.x, model.doorCenter.y)
        doorCrop.zPosition = 2.5
        doorCrop.maskNode = SKSpriteNode(color: .white, size: CGSize(width: 38 * s, height: 118 * s))
        doorPerson.size = CGSize(width: 63 * s, height: 97 * s)
        doorCrop.addChild(doorPerson)
        doorCrop.isHidden = true
        node.addChild(doorCrop)

        for (door, home) in [(doorLeft, doorLeftHome), (doorRight, doorRightHome)] {
            door.position = home
            door.zPosition = 3
            node.addChild(door)
        }
    }

    /// Slides the door leaves apart: 0 closed, 1 open.
    func setDoor(_ open: CGFloat) {
        doorLeft.position = CGPoint(x: doorLeftHome.x - 18 * s * open, y: doorLeftHome.y)
        doorRight.position = CGPoint(x: doorRightHome.x + 18 * s * open, y: doorRightHome.y)
    }

    /// Resting y of a passenger in seat j (before sway and pop).
    func seatBase(_ j: Int) -> CGFloat { seats[j].userData?["base"] as? CGFloat ?? 0 }

    /// Wheel centres in the same local space.
    var wheelCenters: [CGPoint] { [local(82, model.height - 40), local(244, model.height - 40)] }
}
