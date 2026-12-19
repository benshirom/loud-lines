// Starts the Windows app: one instance only (a second start hands its arguments to the first and exits),
// then the Flutter window with the desktop pane (Phase 5 step 7).
// Owns the process start and the message loop.

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>

#include "desktop_pane.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

// The window title, also used to find the running instance.
constexpr wchar_t kTitle[] = L"Loud Lines";

// Hands this start's command line to the running instance, if there is one. Returns true when one runs.
bool HandOverToRunningInstance() {
  // A named mutex per signed-in Windows user ("Local\"): two people on one PC each get their own app.
  CreateMutexW(nullptr, FALSE, L"Local\\LoudLines.SingleInstance");
  if (GetLastError() != ERROR_ALREADY_EXISTS) return false;
  // The first copy may still be starting: give its window a few seconds to appear (an invite link must not be lost).
  HWND running = nullptr;
  for (int i = 0; i < 50 && running == nullptr; ++i) {
    running = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", kTitle);
    if (running == nullptr) Sleep(100);
  }
  if (running != nullptr) {
    std::wstring command_line = GetCommandLineW();
    COPYDATASTRUCT data{};
    data.dwData = DesktopPane::kArgsCopyTag;
    data.cbData = static_cast<DWORD>((command_line.size() + 1) * sizeof(wchar_t));
    data.lpData = command_line.data();
    SendMessageTimeoutW(running, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data),
                        SMTO_ABORTIFHUNG, 3000, nullptr);
  }
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (HandOverToRunningInstance()) {
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // The pane moves and sizes itself from its saved place (DesktopPane::Start).
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(400, 690);
  if (!window.Create(kTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
