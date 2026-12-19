// Hosts the Flutter view in a Win32 window and connects native helpers to Dart.
// Owns the Flutter controller, the desktop pane, the tray icon and the "loudlines/pane" channel (Phase 5
// steps 7 and 8). Closing hides the pane to the tray; only Quit ends the app.
// Created by main.cpp.

#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  pane_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "loudlines/pane",
          &flutter::StandardMethodCodec::GetInstance());
  pane_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandlePaneCall(call, std::move(result));
      });
  pane_ = std::make_unique<DesktopPane>(GetHandle());
  pane_->on_args = [this](const std::wstring& args) {
    pane_channel_->InvokeMethod(
        "args", std::make_unique<flutter::EncodableValue>(Utf8FromUtf16(args.c_str())));
  };
  pane_->Start(flutter_controller_->view()->GetNativeWindow());
  tray_ = std::make_unique<TrayIcon>(GetHandle(), pane_.get());
  tray_->on_quit = [this]() { Quit(); };
  tray_->on_mode_changed = [this](DesktopPane::Mode mode) {
    pane_channel_->InvokeMethod(
        "modeChanged", std::make_unique<flutter::EncodableValue>(std::string(DesktopPane::ModeName(mode))));
  };
  tray_->Add();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
    pane_->OnShown();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::HandlePaneCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "setMode") {
    const auto* name = std::get_if<std::string>(call.arguments());
    const auto mode = name ? DesktopPane::ModeFromName(*name) : std::nullopt;
    if (!mode) {
      result->Error("bad_mode", "Use normal, desktop or pinned.");
      return;
    }
    pane_->SetMode(*mode);
    result->Success();
  } else if (method == "mode") {
    result->Success(flutter::EncodableValue(std::string(DesktopPane::ModeName(pane_->mode()))));
  } else if (method == "startDrag") {
    pane_->StartDrag();
    result->Success();
  } else if (method == "minimize") {
    ShowWindow(GetHandle(), SW_MINIMIZE);
    result->Success();
  } else if (method == "hide") {
    result->Success();
    PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
  } else if (method == "quit") {
    result->Success();
    Quit();
  } else if (method == "state") {
    result->Success(flutter::EncodableValue(pane_->StateJson()));
#ifdef LL_TEST_HOOKS
  } else if (method == "pressShowDesktop") {
    DesktopPane::PressShowDesktop();
    result->Success();
  } else if (method == "clickCenter") {
    pane_->ClickCenter();
    result->Success();
#endif
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::Quit() {
  quitting_ = true;
  PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
}

void FlutterWindow::OnDestroy() {
  tray_ = nullptr;
  pane_ = nullptr;
  pane_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Closing (the pane's close button, Alt+F4) hides the pane; the tray icon brings it back.
  if (message == WM_CLOSE && !quitting_) {
    ShowWindow(hwnd, SW_HIDE);
    return 0;
  }
  if (tray_) {
    std::optional<LRESULT> handled = tray_->HandleMessage(message, wparam, lparam);
    if (handled) {
      return *handled;
    }
  }
  // The desktop pane sees every message first (frame, edges, z-order, minimize, Explorer restart).
  if (pane_) {
    std::optional<LRESULT> handled =
        pane_->HandleMessage(message, wparam, lparam);
    if (handled) {
      return *handled;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
