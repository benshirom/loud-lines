// The pane's icon in the Windows tray (Phase 5 step 8): a click shows the pane, a right click opens a menu
// (show, desktop / on top / normal window, start with Windows, quit). Owns the icon, its menu and putting
// the icon back after Explorer restarts. Used by FlutterWindow.

#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

#include <functional>
#include <optional>

#include "desktop_pane.h"

// One tray icon for the pane window.
class TrayIcon {
 public:
  // Menu commands. They arrive as WM_COMMAND, so evals/win_tray_check.ps1 can send them too.
  enum Command : UINT {
    kShow = 0x4C01,
    kDesktop = 0x4C02,
    kPinned = 0x4C03,
    kNormal = 0x4C04,
    kStartWithWindows = 0x4C05,
    kQuit = 0x4C06,
  };

  // The icon's id under the window (Shell_NotifyIconGetRect finds it with this).
  static constexpr UINT kIconId = 1;

  // Window property: 1 when Windows took the icon (read by evals/win_tray_check.ps1).
  static constexpr wchar_t kAddedProperty[] = L"LoudLines.TrayIcon";

  TrayIcon(HWND window, DesktopPane* pane);
  ~TrayIcon();

  // Puts the icon in the tray.
  void Add();

  // Handles the icon's clicks, the menu commands and Explorer restarts.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

  // Called after the mode changed from the menu (so the pane bar can show it).
  std::function<void(DesktopPane::Mode)> on_mode_changed;

  // Called when "Quit" is chosen.
  std::function<void()> on_quit;

 private:
  static constexpr UINT kCallbackMessage = WM_APP + 0x4C;

  void ShowPane();
  void ShowMenu(POINT where);
  void SetMode(DesktopPane::Mode mode);

  HWND window_;
  DesktopPane* pane_;
  HICON icon_ = nullptr;
  bool added_ = false;
  UINT taskbar_created_message_;
};

#endif  // RUNNER_TRAY_ICON_H_
