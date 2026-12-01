import UIKit
import Flutter

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // La pantalla no se apaga mientras se reproduce un vídeo.
    if let messenger = registrar(forPlugin: "MerakitalesScreen")?.messenger() {
      FlutterMethodChannel(name: "merakitales/screen", binaryMessenger: messenger)
        .setMethodCallHandler { call, result in
          UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool ?? false
          result(nil)
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
