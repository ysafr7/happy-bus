import SpriteKit
import UIKit

/// Hosts the SpriteKit scenes: first the splash (loading) scene, then the game.
/// Scenes are always 390 points tall; their width follows the screen's aspect ratio,
/// so iPad simply shows less road to each side.
final class GameViewController: UIViewController {
    private var skView: SKView { view as! SKView }
    private var splash: SplashScene?
    private var game: GameScene?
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

        if let game {
            game.safeInsets = sceneInsets
            if game.size != sceneSize { game.size = sceneSize }
        } else if let splash {
            splash.safeInsets = sceneInsets
            if splash.size != sceneSize { splash.size = sceneSize }
        } else {
            let s = SplashScene(size: sceneSize)
            s.scaleMode = .aspectFill
            s.safeInsets = sceneInsets
            s.onPlay = { [weak self] in self?.startGame() }
            skView.presentScene(s)
            splash = s
        }
    }

    private func startGame() {
        let g = GameScene(size: sceneSize)
        g.scaleMode = .aspectFill
        g.safeInsets = sceneInsets
        game = g
        skView.presentScene(g, transition: .fade(with: Palette.sky, duration: 0.6))
        splash = nil
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
}
