import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var privacyEnabled: Bool {
    (UIApplication.shared.delegate as? AppDelegate)?.privacyEnabled ?? false
  }
  private var privacyCover: UIView?
  private var privacyObserver: NSObjectProtocol?
  private var captureObserver: NSObjectProtocol?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    privacyObserver = NotificationCenter.default.addObserver(
      forName: Notification.Name("HomerollPrivacyChanged"), object: nil, queue: .main
    ) { [weak self] _ in self?.updatePrivacyCover() }
    updatePrivacyCover()
    captureObserver = NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.updatePrivacyCover() }
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    updatePrivacyCover(inactive: true)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    updatePrivacyCover()
  }

  private func updatePrivacyCover(inactive: Bool = false) {
    guard let window = window else { return }
    let hide = privacyEnabled && (inactive || window.windowScene?.activationState != .foregroundActive
      || window.screen.isCaptured)
    if hide && privacyCover == nil {
      let cover = UIView(frame: window.bounds)
      cover.backgroundColor = .systemBackground
      cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      window.addSubview(cover)
      privacyCover = cover
    } else if !hide {
      privacyCover?.removeFromSuperview()
      privacyCover = nil
    }
  }

  deinit {
    if let observer = captureObserver { NotificationCenter.default.removeObserver(observer) }
    if let observer = privacyObserver { NotificationCenter.default.removeObserver(observer) }
  }
}
