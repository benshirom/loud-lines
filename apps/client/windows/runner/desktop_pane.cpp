// Desktop pane behavior. See desktop_pane.h.
// The desktop mode makes the window owned by the desktop (Progman), keeps it at the bottom of the
// z-order, and brings it back if the system minimizes it (for example after Win+D). The window has no
// title bar: the whole window is client area, a thin painted edge around the Flutter view resizes it,
// and Flutter's drag strip moves it (StartDrag).

#include "desktop_pane.h"

#include <windowsx.h>

#include <algorithm>
#include <sstream>

namespace {

// Posted to ourselves to restore the window after the system minimized it.
constexpr UINT kRestoreMessage = WM_APP + 41;

// Space around the first placement, and the edge that resizes, in logical pixels.
constexpr int kPaneMargin = 40;
constexpr int kEdge = 6;
// The painted ink line inside the edge (direction A's black border).
constexpr int kInk = 3;  // Sizes.border in lib/design/tokens.dart
// The smallest pane, in logical pixels.
constexpr int kMinWidth = 240;
constexpr int kMinHeight = 300;

constexpr COLORREF kPaper = RGB(0xF2, 0xEB, 0xDD);
constexpr COLORREF kInkColor = RGB(0x14, 0x14, 0x14);

}  // namespace

DesktopPane::DesktopPane(HWND window)
    : window_(window),
      taskbar_created_message_(RegisterWindowMessageW(L"TaskbarCreated")) {}

int DesktopPane::Scaled(int logical) const {
  return MulDiv(logical, GetDpiForWindow(window_), 96);
}

void DesktopPane::Start(HWND child) {
  child_ = child;
  settings_ = PaneSettings::Load();
  // No caption, no system frame; a thick frame keeps Windows' snapping and resize cursor logic.
  LONG_PTR style = GetWindowLongPtrW(window_, GWL_STYLE);
  style = (style & ~(WS_CAPTION | WS_OVERLAPPEDWINDOW)) | WS_POPUP | WS_THICKFRAME | WS_MINIMIZEBOX |
          WS_SYSMENU;
  SetWindowLongPtrW(window_, GWL_STYLE, style);

  RECT saved{settings_.left, settings_.top, settings_.left + Scaled(settings_.width),
             settings_.top + Scaled(settings_.height)};
  if (settings_.placed && MonitorFromRect(&saved, MONITOR_DEFAULTTONULL) != nullptr) {
    SetWindowPos(window_, nullptr, saved.left, saved.top, saved.right - saved.left,
                 saved.bottom - saved.top, SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    Log("placed where it was");
  } else {
    PlaceAsPane();
  }
  mode_ = ModeFromName(settings_.mode).value_or(Mode::kDesktop);
  LayoutChild();
  Log(std::string("start, saved mode ") + ModeName(mode_));
}

void DesktopPane::OnShown() {
  shown_ = true;
  ApplyMode();
}

void DesktopPane::SetMode(Mode mode) {
  mode_ = mode;
  ApplyMode();
  Save();
  Log(std::string("mode ") + ModeName(mode_));
}

void DesktopPane::StartDrag() {
  // The press went to the Flutter view; hand it to Windows as a press on a title bar.
  ReleaseCapture();
  SendMessageW(window_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
}

void DesktopPane::ApplyMode() {
  // Hide while changing the tool-window style, so the taskbar notices the change.
  const bool was_visible = IsWindowVisible(window_);
  ShowWindow(window_, SW_HIDE);

  LONG_PTR ex_style = GetWindowLongPtrW(window_, GWL_EXSTYLE);
  HWND owner = nullptr;
  HWND z_order = HWND_NOTOPMOST;
  switch (mode_) {
    case Mode::kNormal:
      ex_style = (ex_style & ~WS_EX_TOOLWINDOW) | WS_EX_APPWINDOW;
      break;
    case Mode::kDesktop:
      // A tool window has no taskbar button and is not in Alt+Tab.
      ex_style = (ex_style | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW;
      // Owned by the desktop window: "show desktop" leaves the desktop's own windows alone.
      owner = FindWindowW(L"Progman", nullptr);
      if (owner == nullptr) Log("progman not found");
      z_order = HWND_BOTTOM;
      break;
    case Mode::kPinned:
      ex_style = (ex_style | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW;
      z_order = HWND_TOPMOST;
      break;
  }
  SetWindowLongPtrW(window_, GWL_EXSTYLE, ex_style);
  // For a top-level window, GWLP_HWNDPARENT sets the owner, not the parent.
  SetWindowLongPtrW(window_, GWLP_HWNDPARENT, reinterpret_cast<LONG_PTR>(owner));
  // Only a pane that was showing: one hidden to the tray stays hidden after sleep or an Explorer restart.
  if (was_visible) {
    ShowWindow(window_, IsIconic(window_) ? SW_SHOWNOACTIVATE : SW_SHOWNA);
  }
  SetWindowPos(window_, z_order, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

std::optional<LRESULT> DesktopPane::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == taskbar_created_message_) {
    // Explorer restarted: the old Progman is gone, so attach to the new one.
    Log("explorer restarted");
    if (mode_ != Mode::kNormal) ApplyMode();
    return std::nullopt;
  }
  switch (message) {
    case WM_NCCALCSIZE:
      // The whole window is client area: no title bar and no system border.
      if (wparam == TRUE) return 0;
      break;
    case WM_NCHITTEST:
      return HitTest(lparam);
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize = {Scaled(kMinWidth), Scaled(kMinHeight)};
      return 0;
    }
    case WM_PAINT:
      PaintEdge();
      return 0;
    case WM_ERASEBKGND:
      return 1;  // painted in WM_PAINT
    case WM_WINDOWPOSCHANGING:
      if (mode_ == Mode::kDesktop) {
        // Stay under every other window, even after a click on the pane.
        auto* position = reinterpret_cast<WINDOWPOS*>(lparam);
        position->hwndInsertAfter = HWND_BOTTOM;
        position->flags &= ~SWP_NOZORDER;
      }
      break;
    case WM_SIZE:
      if (mode_ == Mode::kDesktop && wparam == SIZE_MINIMIZED) {
        Log("minimized by system, restoring");
        PostMessageW(window_, kRestoreMessage, 0, 0);
        return 0;
      }
      LayoutChild();
      return 0;
    case WM_EXITSIZEMOVE:
      Save();
      break;
    case kRestoreMessage:
      ShowWindow(window_, SW_SHOWNOACTIVATE);
      SetWindowPos(window_, HWND_BOTTOM, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
      Log("restored");
      return 0;
    case WM_DISPLAYCHANGE:
      Log("display changed");
      KeepOnScreen();
      break;
    case WM_DPICHANGED: {
      // Keep the pane's own logical size (spike S4: the suggested size distorted it). Only the
      // suggested top-left corner is used, so the pane stays where Windows moved it.
      const UINT dpi = HIWORD(wparam);
      const auto* suggested = reinterpret_cast<RECT*>(lparam);
      SetWindowPos(window_, nullptr, suggested->left, suggested->top,
                   MulDiv(settings_.width, dpi, 96), MulDiv(settings_.height, dpi, 96),
                   SWP_NOZORDER | SWP_NOACTIVATE);
      Log("scale changed to dpi " + std::to_string(dpi));
      KeepOnScreen();
      Save();
      return 0;
    }
    case WM_SETTINGCHANGE:
      if (wparam == SPI_SETWORKAREA) {
        Log("work area changed");
        KeepOnScreen();
      }
      break;
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMSUSPEND) Log("going to sleep");
      if (wparam == PBT_APMRESUMEAUTOMATIC) {
        Log("woke up");
        if (mode_ != Mode::kNormal) ApplyMode();
        KeepOnScreen();
      }
      break;
    case WM_COPYDATA: {
      // A second start of the app: show this one and pass its arguments on (single instance).
      const auto* data = reinterpret_cast<COPYDATASTRUCT*>(lparam);
      if (data == nullptr || data->dwData != kArgsCopyTag) break;
      std::wstring args(static_cast<const wchar_t*>(data->lpData), data->cbData / sizeof(wchar_t));
      while (!args.empty() && args.back() == L'\0') args.pop_back();
      Log("second start");
      if (IsIconic(window_)) ShowWindow(window_, SW_RESTORE);
      ShowWindow(window_, SW_SHOWNA);
      if (mode_ == Mode::kNormal) SetForegroundWindow(window_);
      if (on_args) on_args(args);
      return TRUE;
    }
  }
  return std::nullopt;
}

LRESULT DesktopPane::HitTest(LPARAM lparam) const {
  POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  RECT rect;
  GetWindowRect(window_, &rect);
  const int edge = Scaled(kEdge);
  const int corner = edge * 3;
  const bool left = point.x < rect.left + edge;
  const bool right = point.x >= rect.right - edge;
  const bool top = point.y < rect.top + edge;
  const bool bottom = point.y >= rect.bottom - edge;
  const bool near_left = point.x < rect.left + corner;
  const bool near_right = point.x >= rect.right - corner;
  const bool near_top = point.y < rect.top + corner;
  const bool near_bottom = point.y >= rect.bottom - corner;
  if ((top && near_left) || (left && near_top)) return HTTOPLEFT;
  if ((top && near_right) || (right && near_top)) return HTTOPRIGHT;
  if ((bottom && near_left) || (left && near_bottom)) return HTBOTTOMLEFT;
  if ((bottom && near_right) || (right && near_bottom)) return HTBOTTOMRIGHT;
  if (left) return HTLEFT;
  if (right) return HTRIGHT;
  if (top) return HTTOP;
  if (bottom) return HTBOTTOM;
  return HTCLIENT;
}

void DesktopPane::LayoutChild() {
  RECT client;
  GetClientRect(window_, &client);
  // Remember the pane's own logical size (not while minimized: the size is then meaningless).
  if (!IsIconic(window_) && client.right > 0 && client.bottom > 0) {
    const UINT dpi = GetDpiForWindow(window_);
    RECT window;
    GetWindowRect(window_, &window);
    settings_.width = MulDiv(window.right - window.left, 96, dpi);
    settings_.height = MulDiv(window.bottom - window.top, 96, dpi);
  }
  if (child_ == nullptr) return;
  const int edge = Scaled(kEdge);
  MoveWindow(child_, edge, edge, std::max(0L, client.right - 2 * edge),
             std::max(0L, client.bottom - 2 * edge), TRUE);
  InvalidateRect(window_, nullptr, FALSE);
}

void DesktopPane::PaintEdge() {
  PAINTSTRUCT paint;
  HDC dc = BeginPaint(window_, &paint);
  RECT client;
  GetClientRect(window_, &client);
  HBRUSH ink = CreateSolidBrush(kInkColor);
  HBRUSH paper = CreateSolidBrush(kPaper);
  FillRect(dc, &client, ink);
  RECT inside = client;
  const int line = Scaled(kInk);
  InflateRect(&inside, -line, -line);
  FillRect(dc, &inside, paper);
  DeleteObject(ink);
  DeleteObject(paper);
  EndPaint(window_, &paint);
}

void DesktopPane::Save() {
  RECT rect;
  GetWindowRect(window_, &rect);
  if (IsIconic(window_)) return;
  settings_.left = rect.left;
  settings_.top = rect.top;
  settings_.mode = ModeName(mode_);
  settings_.placed = true;
  if (!settings_.Save()) Log("settings not saved");
}

void DesktopPane::PlaceAsPane() {
  MONITORINFO info{sizeof(info)};
  GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTOPRIMARY), &info);
  const RECT& work = info.rcWork;
  const int margin = Scaled(kPaneMargin);
  const int width = Scaled(settings_.width);
  // A short screen gets a shorter pane, never one that runs off the bottom.
  const int height = std::min<int>(Scaled(settings_.height), work.bottom - work.top - 2 * margin);
  SetWindowPos(window_, nullptr, work.right - width - margin, work.top + margin, width, height,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  Log("placed at the top right");
}

void DesktopPane::KeepOnScreen() {
  // After a monitor is removed the window can be left in empty space.
  if (MonitorFromWindow(window_, MONITOR_DEFAULTTONULL) == nullptr) {
    Log("off screen, moving back");
    PlaceAsPane();
    Save();
  }
}

bool DesktopPane::IsVisibleOnScreen() const {
  if (!IsWindowVisible(window_) || IsIconic(window_)) return false;
  RECT rect;
  GetWindowRect(window_, &rect);
  const POINT center{(rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2};
  // Whatever is really drawn at that point; our Flutter view is a child, so compare roots.
  HWND at = WindowFromPoint(center);
  return at != nullptr && GetAncestor(at, GA_ROOT) == window_;
}

#ifdef LL_TEST_HOOKS
void DesktopPane::PressShowDesktop() {
  INPUT keys[4] = {};
  for (INPUT& key : keys) key.type = INPUT_KEYBOARD;
  keys[0].ki.wVk = VK_LWIN;
  keys[1].ki.wVk = 'D';
  keys[2].ki.wVk = 'D';
  keys[2].ki.dwFlags = KEYEVENTF_KEYUP;
  keys[3].ki.wVk = VK_LWIN;
  keys[3].ki.dwFlags = KEYEVENTF_KEYUP;
  SendInput(4, keys, sizeof(INPUT));
}

void DesktopPane::ClickCenter() const {
  RECT rect;
  GetWindowRect(window_, &rect);
  POINT saved;
  GetCursorPos(&saved);
  SetCursorPos((rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2);
  INPUT clicks[2] = {};
  clicks[0].type = clicks[1].type = INPUT_MOUSE;
  clicks[0].mi.dwFlags = MOUSEEVENTF_LEFTDOWN;
  clicks[1].mi.dwFlags = MOUSEEVENTF_LEFTUP;
  SendInput(2, clicks, sizeof(INPUT));
  // Put the user's mouse back where it was.
  SetCursorPos(saved.x, saved.y);
}
#endif

std::string DesktopPane::StateJson() const {
  RECT rect;
  GetWindowRect(window_, &rect);
  std::ostringstream json;
  json << "{\"mode\":\"" << ModeName(mode_) << "\",\"visible\":"
       << (IsVisibleOnScreen() ? "true" : "false")
       << ",\"minimized\":" << (IsIconic(window_) ? "true" : "false") << ",\"rect\":["
       << rect.left << "," << rect.top << "," << rect.right << "," << rect.bottom
       << "],\"logical\":[" << settings_.width << "," << settings_.height
       << "],\"dpi\":" << GetDpiForWindow(window_) << ",\"events\":[";
  for (size_t i = 0; i < events_.size(); i++) {
    json << (i ? "," : "") << "\"" << events_[i] << "\"";
  }
  json << "]}";
  return json.str();
}

void DesktopPane::Log(const std::string& event) {
  // Plain text only (no quotes), so StateJson can embed it as is.
  events_.push_back(std::to_string(GetTickCount64()) + " " + event);
}

std::optional<DesktopPane::Mode> DesktopPane::ModeFromName(const std::string& name) {
  if (name == "normal") return Mode::kNormal;
  if (name == "desktop") return Mode::kDesktop;
  if (name == "pinned") return Mode::kPinned;
  return std::nullopt;
}

const char* DesktopPane::ModeName(Mode mode) {
  switch (mode) {
    case Mode::kNormal:
      return "normal";
    case Mode::kDesktop:
      return "desktop";
    case Mode::kPinned:
      return "pinned";
  }
  return "unknown";
}
