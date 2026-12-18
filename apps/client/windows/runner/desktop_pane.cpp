// Spike S4: desktop pane behavior. See desktop_pane.h.
// The desktop mode makes the window owned by the desktop (Progman), keeps it at the bottom
// of the z-order, and brings it back if the system minimizes it (for example after Win+D).

#include "desktop_pane.h"

#include <sstream>

namespace {

// Posted to ourselves to restore the window after the system minimized it.
constexpr UINT kRestoreMessage = WM_APP + 41;

// Size of the pane in logical pixels when it is placed for the first time.
constexpr int kPaneSize = 480;
constexpr int kPaneMargin = 40;

}  // namespace

DesktopPane::DesktopPane(HWND window)
    : window_(window),
      taskbar_created_message_(RegisterWindowMessageW(L"TaskbarCreated")) {}

void DesktopPane::SetMode(Mode mode) {
  mode_ = mode;
  if (mode_ != Mode::kNormal && !placed_) {
    PlaceAsPane();
    placed_ = true;
  }
  ApplyMode();
  Log(std::string("mode ") + ModeName(mode_));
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
      ex_style &= ~WS_EX_TOOLWINDOW;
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
  if (mode_ != Mode::kNormal || was_visible) {
    ShowWindow(window_, IsIconic(window_) ? SW_SHOWNOACTIVATE : SW_SHOWNA);
  }
  SetWindowPos(window_, z_order, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

std::optional<LRESULT> DesktopPane::HandleMessage(UINT message, WPARAM wparam,
                                                  LPARAM lparam) {
  if (message == taskbar_created_message_) {
    // Explorer restarted: the old Progman is gone, so attach to the new one.
    Log("explorer restarted");
    if (mode_ != Mode::kNormal) ApplyMode();
    return std::nullopt;
  }
  switch (message) {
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
      }
      break;
    case kRestoreMessage:
      ShowWindow(window_, SW_SHOWNOACTIVATE);
      SetWindowPos(window_, HWND_BOTTOM, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
      Log("restored");
      return 0;
    case WM_DISPLAYCHANGE:
      Log("display changed");
      KeepOnScreen();
      break;
    case WM_DPICHANGED:
      // The runner already resizes for the new scale; we only record it.
      Log("scale changed to dpi " + std::to_string(HIWORD(wparam)));
      break;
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
  }
  return std::nullopt;
}

void DesktopPane::PlaceAsPane() {
  const UINT dpi = GetDpiForWindow(window_);
  const int size = MulDiv(kPaneSize, dpi, 96);
  const int margin = MulDiv(kPaneMargin, dpi, 96);
  MONITORINFO info{sizeof(info)};
  GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTOPRIMARY), &info);
  const RECT& work = info.rcWork;
  SetWindowPos(window_, nullptr, work.right - size - margin, work.top + margin,
               size, size, SWP_NOZORDER | SWP_NOACTIVATE);
}

void DesktopPane::KeepOnScreen() {
  // After a monitor is removed the window can be left in empty space.
  if (MonitorFromWindow(window_, MONITOR_DEFAULTTONULL) == nullptr) {
    Log("off screen, moving back");
    PlaceAsPane();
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

std::string DesktopPane::StateJson() const {
  RECT rect;
  GetWindowRect(window_, &rect);
  std::ostringstream json;
  json << "{\"mode\":\"" << ModeName(mode_) << "\",\"visible\":"
       << (IsVisibleOnScreen() ? "true" : "false")
       << ",\"minimized\":" << (IsIconic(window_) ? "true" : "false")
       << ",\"rect\":[" << rect.left << "," << rect.top << "," << rect.right
       << "," << rect.bottom << "],\"dpi\":" << GetDpiForWindow(window_)
       << ",\"events\":[";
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

std::optional<DesktopPane::Mode> DesktopPane::ModeFromName(
    const std::string& name) {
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
