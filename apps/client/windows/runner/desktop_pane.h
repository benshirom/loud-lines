// Spike S4: keeps the app window "on the desktop" (under all windows, still there after Win+D),
// or pinned on top, or normal. Owns the window style, owner, z-order and the event log of the pane.
// Used by FlutterWindow, which forwards window messages and the "loudlines/pane" channel calls.

#ifndef RUNNER_DESKTOP_PANE_H_
#define RUNNER_DESKTOP_PANE_H_

#include <windows.h>

#include <optional>
#include <string>
#include <vector>

// The desktop pane behavior of one top-level window.
class DesktopPane {
 public:
  enum class Mode { kNormal, kDesktop, kPinned };

  explicit DesktopPane(HWND window);

  // Switches mode. The first switch away from normal also moves the window
  // to a pane-sized spot at the top right of the screen.
  void SetMode(Mode mode);
  Mode mode() const { return mode_; }

  // Gives the pane a chance to handle a window message first.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

  // True when the center of the window is really showing on screen.
  bool IsVisibleOnScreen() const;

  // Presses Win+D (show desktop), as a user would. For the automatic test.
  static void PressShowDesktop();

  // Clicks the center of the window with the real mouse. For the automatic test.
  void ClickCenter() const;

  // Current state and every event so far, as one JSON object.
  std::string StateJson() const;

  static std::optional<Mode> ModeFromName(const std::string& name);
  static const char* ModeName(Mode mode);

 private:
  void ApplyMode();
  void PlaceAsPane();
  void KeepOnScreen();
  void Log(const std::string& event);

  HWND window_;
  Mode mode_ = Mode::kNormal;
  bool placed_ = false;
  // Explorer broadcasts this message when it restarts (the taskbar is created again).
  UINT taskbar_created_message_;
  std::vector<std::string> events_;
};

#endif  // RUNNER_DESKTOP_PANE_H_
