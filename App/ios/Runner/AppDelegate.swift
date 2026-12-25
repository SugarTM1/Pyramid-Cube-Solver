import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var lifetimeStore: LifetimeStore?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    lifetimeStore = LifetimeStore(
      messenger: engineBridge.applicationRegistrar.messenger(), firstPaidBuild: 11
    )
    let supportChannel = FlutterMethodChannel(
      name: "pyramid/ios_support",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    supportChannel.setMethodCallHandler { call, result in
      guard call.method == "openPrivacyPolicy" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let url = URL(string: "https://app.notion.com/p/Privacy-Policy-401a0988b70c8068a8fdd074f193a3c0") else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { opened in
        result(opened)
      }
    }
  }
}
