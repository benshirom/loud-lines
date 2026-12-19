// The pane's icon in the Windows tray (Phase 5 step 8): a click shows the pane, a right click opens a menu
// (show, desktop / on top / normal window, start with Windows, quit). Owns the icon, its menu and putting
// the icon back after Explorer restarts. Used by FlutterWindow.

#include "tray_icon.h"

#include <shellapi.h>
#include <windowsx.h>

#include "resource.h"
#include "start_with_windows.h"

namespace {

// Menu texts in the language of Windows (Hebrew or English).
struct MenuTexts {
  const wchar_t* show;
  const wchar_t* desktop;
  const wchar_t* pinned;
  const wchar_t* normal;
  const wchar_t* start_with_windows;
  const wchar_t* quit;
};

// Hebrew, written as \u escapes so the compiler reads them the same on every machine.
constexpr MenuTexts kHebrew{L"\u05d4\u05e6\u05d2\u05ea Loud Lines", L"\u05e2\u05dc \u05e9\u05d5\u05dc\u05d7\u05df \u05d4\u05e2\u05d1\u05d5\u05d3\u05d4", L"\u05ea\u05de\u05d9\u05d3 \u05de\u05e2\u05dc \u05d7\u05dc\u05d5\u05e0\u05d5\u05ea \u05d0\u05d7\u05e8\u05d9\u05dd",
                            L"\u05d7\u05dc\u05d5\u05df \u05e8\u05d2\u05d9\u05dc", L"\u05d4\u05e4\u05e2\u05dc\u05d4 \u05e2\u05dd Windows", L"\u05d9\u05e6\u05d9\u05d0\u05d4"};
constexpr MenuTexts kEnglish{L"Show Loud Lines", L"On the desktop", L"Always on top",
                             L"Normal window", L"Start with Windows", L"Quit"};

bool WindowsIsHebrew() {
  return PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_HEBREW;
}

}  // namespace

TrayIcon::TrayIcon(HWND window, DesktopPane* pane)
    : window_(window),
      pane_(pane),
      taskbar_created_message_(RegisterWindowMessageW(L"TaskbarCreated")) {
  icon_ = static_cast<HICON>(LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON),
                                        IMAGE_ICON, GetSystemMetrics(SM_CXSMICON),
                                        GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
}

TrayIcon::~TrayIcon() {
  RemovePropW(window_, kAddedProperty);
  if (added_) {
    NOTIFYICONDATAW data{};
    data.cbSize = sizeof(data);
    data.hWnd = window_;
    data.uID = kIconId;
    Shell_NotifyIconW(NIM_DELETE, &data);
  }
  if (icon_ != nullptr) DestroyIcon(icon_);
}

void TrayIcon::Add() {
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kIconId;
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kCallbackMessage;
  data.hIcon = icon_;
  wcscpy_s(data.szTip, L"Loud Lines");
  // After an Explorer restart the old icon is gone; adding again is the way back.
  added_ = Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
  // Windows 11 does not tell other programs where a hidden tray icon is, so the eval reads this instead.
  SetPropW(window_, kAddedProperty, reinterpret_cast<HANDLE>(static_cast<INT_PTR>(added_ ? 1 : 0)));
  if (added_) {
    data.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &data);
  }
}

std::optional<LRESULT> TrayIcon::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == taskbar_created_message_) {
    Add();
    return std::nullopt;  // The pane also needs this message.
  }
  if (message == kCallbackMessage) {
    // Version 4: the event is in the low word of lparam, the point in wparam.
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
        ShowPane();
        break;
      case WM_CONTEXTMENU:
        ShowMenu(POINT{GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam)});
        break;
    }
    return 0;
  }
  if (message == WM_COMMAND && HIWORD(wparam) == 0) {
    switch (LOWORD(wparam)) {
      case kShow:
        ShowPane();
        return 0;
      case kDesktop:
        SetMode(DesktopPane::Mode::kDesktop);
        return 0;
      case kPinned:
        SetMode(DesktopPane::Mode::kPinned);
        return 0;
      case kNormal:
        SetMode(DesktopPane::Mode::kNormal);
        return 0;
      case kStartWithWindows:
        start_with_windows::Set(!start_with_windows::IsOn());
        return 0;
      case kQuit:
        if (on_quit) on_quit();
        return 0;
    }
  }
  return std::nullopt;
}

void TrayIcon::ShowPane() {
  if (IsIconic(window_)) ShowWindow(window_, SW_RESTORE);
  ShowWindow(window_, SW_SHOW);
  SetForegroundWindow(window_);
}

void TrayIcon::SetMode(DesktopPane::Mode mode) {
  pane_->SetMode(mode);
  ShowPane();
  if (on_mode_changed) on_mode_changed(mode);
}

void TrayIcon::ShowMenu(POINT where) {
  const MenuTexts& texts = WindowsIsHebrew() ? kHebrew : kEnglish;
  const DesktopPane::Mode mode = pane_->mode();
  HMENU menu = CreatePopupMenu();
  if (menu == nullptr) return;
  AppendMenuW(menu, MF_STRING, kShow, texts.show);
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kDesktop, texts.desktop);
  AppendMenuW(menu, MF_STRING, kPinned, texts.pinned);
  AppendMenuW(menu, MF_STRING, kNormal, texts.normal);
  const UINT checked = mode == DesktopPane::Mode::kDesktop  ? kDesktop
                       : mode == DesktopPane::Mode::kPinned ? kPinned
                                                            : kNormal;
  CheckMenuRadioItem(menu, kDesktop, kNormal, checked, MF_BYCOMMAND);
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING | (start_with_windows::IsOn() ? MF_CHECKED : MF_UNCHECKED),
              kStartWithWindows, texts.start_with_windows);
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, texts.quit);

  // Without this the menu does not close when the user clicks somewhere else.
  SetForegroundWindow(window_);
  UINT flags = TPM_RIGHTBUTTON | TPM_BOTTOMALIGN;
  if (WindowsIsHebrew()) flags |= TPM_LAYOUTRTL | TPM_RIGHTALIGN;
  TrackPopupMenuEx(menu, flags, where.x, where.y, window_, nullptr);
  PostMessageW(window_, WM_NULL, 0, 0);
  DestroyMenu(menu);
}
