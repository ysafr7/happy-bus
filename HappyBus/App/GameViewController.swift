import SpriteKit
import UIKit

/// A scene that keeps its buttons clear of the notch and the home indicator.
protocol SafeAreaScene: AnyObject {
    var safeInsets: UIEdgeInsets { get set }
}

/// Hosts the SpriteKit scenes: the splash (loading) scene, the garage (choose a bus) with the sound
/// settings behind its gear button, the island map, then a place's level.
/// Scenes are always 390 points tall; their width follows the screen's aspect ratio,
/// so iPad simply shows less road to each side.
final class GameViewController: UIViewController {
    private var skView: SKView { view as! SKView }
    private var current: SKScene?
    private var sceneSize = CGSize.zero
    private var sceneInsets = UIEdgeInsets.zero

    override func loadView() {
        let v = SKView()
        v.isMultipleTouchEnabled = true
        v.ignoresSiblingOrder = true
        v.preferredFramesPerSecond = 60
        view = v
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds.size
        guard bounds.width > 0, bounds.height > 0 else { return }
        let k = Tuning.sceneHeight / bounds.height
        sceneSize = CGSize(width: (bounds.width * k).rounded(), height: Tuning.sceneHeight)
        let insets = view.safeAreaInsets
        sceneInsets = UIEdgeInsets(top: insets.top * k, left: insets.left * k,
                                   bottom: insets.bottom * k, right: insets.right * k)

        if let current {
            (current as? SafeAreaScene)?.safeInsets = sceneInsets
            if current.size != sceneSize { current.size = sceneSize }
        } else {
            showSplash(transition: nil)
        }
    }

    private func present(_ scene: SKScene, transition: SKTransition?) {
        scene.scaleMode = .aspectFill
        (scene as? SafeAreaScene)?.safeInsets = sceneInsets
        current = scene
        if let transition { skView.presentScene(scene, transition: transition) } else { skView.presentScene(scene) }
    }

    private func showSplash(transition: SKTransition?) {
        let s = SplashScene(size: sceneSize)
        s.onPlay = { [weak self] in self?.showGarage() }
        present(s, transition: transition)
    }

    private func showGarage() {
        Music.shared.stop()
        let g = GarageScene(size: sceneSize)
        g.onGo = { [weak self] _ in self?.showMap() }
        g.onBack = { [weak self] in self?.showSplash(transition: .fade(with: Palette.paper, duration: 0.5)) }
        g.onSettings = { [weak self] in self?.showSettings() }
        present(g, transition: .fade(with: Palette.paper, duration: 0.5))
    }

    private func showSettings() {
        let s = SettingsScene(size: sceneSize)
        s.onBack = { [weak self] in self?.showGarage() }
        present(s, transition: .fade(with: Palette.paper, duration: 0.4))
    }

    private func showMap() {
        Music.shared.stop()
        let m = MapScene(size: sceneSize)
        m.onPick = { [weak self] loc in self?.startGame(loc) }
        m.onBack = { [weak self] in self?.showGarage() }
        present(m, transition: .fade(with: Palette.sky, duration: 0.5))
    }

    private func startGame(_ location: Location) {
        Music.shared.stop()
        Location.current = location
        UserDefaults.standard.set(location.id, forKey: "location")
        let g = GameScene(size: sceneSize)
        g.onReplay = { [weak self] in self?.startGame(location) }
        g.onMap = { [weak self] in self?.showMap() }
        present(g, transition: .fade(with: location.sky, duration: 0.6))
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
}
