// Declares FlutterWindow: the main app window that hosts the Flutter view.
// Owns the Flutter controller, the desktop pane and its "loudlines/pane" channel (Phase 5 step 7).
// Created by main.cpp.

#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "desktop_pane.h"
#include "tray_icon.h"
#include "win32_window.h"

// A window that hosts the Flutter view and the desktop pane behavior.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // The desktop pane behavior and its channel to Dart.
  std::unique_ptr<DesktopPane> pane_;
  std::unique_ptr<TrayIcon> tray_;
  // True once the user chose Quit; before that, closing only hides the pane (it stays in the tray).
  bool quitting_ = false;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> pane_channel_;

  // Ends the app for real (the tray menu's Quit, or the channel's "quit").
  void Quit();

  // Answers "loudlines/pane" calls: setMode, mode, startDrag, minimize, hide, quit, state (and test hooks).
  void HandlePaneCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
