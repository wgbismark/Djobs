import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Key comes from ios/Flutter/Secrets.xcconfig via Info.plist (GMSApiKey), never from git.
    if let key = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String, !key.isEmpty {
      GMSServices.provideAPIKey(key)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The face check asks whether ML Kit's face models are in the app before using them:
    // without GoogleMVFaceDetectorResources.bundle, ML Kit would crash natively.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DjobsFaceML") {
      let channel = FlutterMethodChannel(name: "djobs/face_ml", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        if call.method == "ready" {
          result(Bundle.main.path(forResource: "GoogleMVFaceDetectorResources", ofType: "bundle") != nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

}
