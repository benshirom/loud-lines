// The iOS app's start, plugins and the "loudlines/widget" channel (Phase 5 step 11).
// Owns saving my newest board image for the home screen widget (App Group folder, BoardWidgetView.swift) and
// asking WidgetKit to reload. Other widget calls (push token, board list) are Android only and answer "not here".

import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var widgetChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LoudLinesWidget") else { return }
    let channel = FlutterMethodChannel(name: "loudlines/widget", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      AppDelegate.handleWidgetCall(call, result: result)
    }
    widgetChannel = channel
  }

  /// Answers one widget channel call from Dart (lib/widget/widget_host.dart).
  static func handleWidgetCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "showImage":
      guard let args = call.arguments as? [String: Any],
        let board = args["board"] as? String,
        let number = args["number"] as? Int,
        let seq = args["seq"] as? Int,
        let png = args["png"] as? FlutterStandardTypedData
      else {
        result(FlutterError(code: "bad_args", message: "board, number, seq and png are needed", details: nil))
        return
      }
      let saved = BoardImageStore.shared.save(png: png.data, board: board, number: number, seq: seq)
      if saved { WidgetCenter.shared.reloadAllTimelines() }
      result(saved)
    case "clearAll":
      BoardImageStore.shared.clear()
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
