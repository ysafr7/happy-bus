import SpriteKit
import UIKit

/// Hosts the single SpriteKit scene. The scene is always 390 points tall;
/// its width follows the screen's aspect ratio, so iPad simply shows less road to each side.
final class GameViewController: UIViewController {
    private var skView: SKView { view as! SKView }
    private var scene: GameScene?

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
        let size = CGSize(width: (bounds.width * k).rounded(), height: Tuning.sceneHeight)
        let insets = view.safeAreaInsets
        let sceneInsets = UIEdgeInsets(top: insets.top * k, left: insets.left * k,
                                       bottom: insets.bottom * k, right: insets.right * k)
        if let scene {
            scene.safeInsets = sceneInsets
            if scene.size != size { scene.size = size }
        } else {
            let s = GameScene(size: size)
            s.scaleMode = .aspectFill
            s.safeInsets = sceneInsets
            skView.presentScene(s)
            scene = s
        }
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
}
