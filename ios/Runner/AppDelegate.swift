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
        switch call.method {
        case "ready":
          result(Bundle.main.path(forResource: "GoogleMVFaceDetectorResources", ofType: "bundle") != nil)
        case "plainJpeg":
          guard let data = (call.arguments as? FlutterStandardTypedData)?.data else {
            result(nil)
            return
          }
          DispatchQueue.global(qos: .userInitiated).async {
            let jpeg = AppDelegate.plainJpeg(data)
            DispatchQueue.main.async {
              result(jpeg.map { FlutterStandardTypedData(bytes: $0) })
            }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  /// The same picture as an ordinary JPEG: pixels upright (no rotation tag), standard
  /// colours, no camera metadata, and at most 1280 on its longest side.
  private nonisolated static func plainJpeg(_ data: Data) -> Data? {
    guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
      return nil
    }
    let shrink = min(1, 1280 / max(image.size.width, image.size.height))
    let size = CGSize(
      width: (image.size.width * shrink).rounded(),
      height: (image.size.height * shrink).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
  }
}
