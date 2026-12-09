import UIKit
import Flutter
import StoreKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // Campañas de instalación: si la app llegó desde un anuncio, Apple (SKAdNetwork) lo avisa a la red
    // de forma anónima. No envía datos del usuario; si no vino de un anuncio, no hace nada.
    if #available(iOS 16.1, *) {
      SKAdNetwork.updatePostbackConversionValue(0, coarseValue: .low, lockWindow: false) { _ in }
    } else if #available(iOS 15.4, *) {
      SKAdNetwork.updatePostbackConversionValue(0) { _ in }
    } else {
      SKAdNetwork.registerAppForAdNetworkAttribution()
    }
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
