import AudioToolbox
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let beepChannel = FlutterMethodChannel(
        name: "com.therath.novapos/beep",
        binaryMessenger: controller.binaryMessenger
      )
      beepChannel.setMethodCallHandler { call, result in
        if call.method == "beep" {
          AudioServicesPlaySystemSound(1057)
          result(nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
