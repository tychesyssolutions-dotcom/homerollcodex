import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  var privacyEnabled = false
  private var privacyChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    privacyChannel = FlutterMethodChannel(
      name: "homeroll/secure", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    privacyChannel?.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setSecure" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.privacyEnabled = call.arguments as? Bool ?? false
      NotificationCenter.default.post(name: Notification.Name("HomerollPrivacyChanged"), object: nil)
      result(nil)
    }
  }
}
