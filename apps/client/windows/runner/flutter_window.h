// Declares FlutterWindow: the main app window that hosts the Flutter view.
// Owns the Flutter controller and, for spike S4, the desktop pane and its channel.
// Created by main.cpp.

#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "desktop_pane.h"
#include "win32_window.h"

// A window that hosts the Flutter view and, for spike S4, the desktop pane behavior.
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

  // Spike S4: desktop pane behavior and its channel to Dart.
  std::unique_ptr<DesktopPane> pane_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> pane_channel_;

  // Answers "loudlines/pane" calls: setMode, state, pressShowDesktop, clickCenter.
  void HandlePaneCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
