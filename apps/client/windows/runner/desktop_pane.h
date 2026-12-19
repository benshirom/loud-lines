// The Windows desktop pane (decision 0006, Phase 5 step 7): a frameless window that stays on the desktop
// (still there after Win+D), or pinned on top, or a normal window. Owns the window style, owner, z-order,
// edges for resizing, its own logical size across scale changes, the saved place, and the event log.
// Used by FlutterWindow, which forwards window messages and the "loudlines/pane" channel calls.

#ifndef RUNNER_DESKTOP_PANE_H_
#define RUNNER_DESKTOP_PANE_H_

#include <windows.h>

#include <functional>
#include <optional>
#include <string>
#include <vector>

#include "pane_settings.h"

// The desktop pane behavior of one top-level window.
class DesktopPane {
 public:
  enum class Mode { kNormal, kDesktop, kPinned };

  // The WM_COPYDATA tag a second start of the app uses to hand its arguments over.
  static constexpr ULONG_PTR kArgsCopyTag = 0x4C4C4152;  // "LLAR"

  explicit DesktopPane(HWND window);

  // Makes the window frameless, puts it where it was last time (or at the top right the first
  // time) and remembers the saved mode. [child] is the Flutter view, laid out inside the edge.
  void Start(HWND child);

  // Applies the saved mode once the window is shown (after Flutter's first frame).
  void OnShown();

  // Switches mode and saves it.
  void SetMode(Mode mode);
  Mode mode() const { return mode_; }

  // Moves the window with the mouse, from a press on the pane's drag strip (Flutter side).
  void StartDrag();

  // Gives the pane a chance to handle a window message first.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

  // Called with the command line of a second start of the app (for example an invite link).
  std::function<void(const std::wstring&)> on_args;

  // True when the center of the window is really showing on screen.
  bool IsVisibleOnScreen() const;

  // Current state and every event so far, as one JSON object.
  std::string StateJson() const;

#ifdef LL_TEST_HOOKS
  // Presses Win+D (show desktop), as a user would. Only in test builds (evals/win2_s4.ps1).
  static void PressShowDesktop();

  // Clicks the center of the window with the real mouse. Only in test builds.
  void ClickCenter() const;
#endif

  static std::optional<Mode> ModeFromName(const std::string& name);
  static const char* ModeName(Mode mode);

 private:
  void ApplyMode();
  void PlaceAsPane();
  void KeepOnScreen();
  void LayoutChild();
  void PaintEdge();
  void Save();
  LRESULT HitTest(LPARAM lparam) const;
  int Scaled(int logical) const;
  void Log(const std::string& event);

  HWND window_;
  HWND child_ = nullptr;
  Mode mode_ = Mode::kNormal;
  bool shown_ = false;
  PaneSettings settings_;
  // Explorer broadcasts this message when it restarts (the taskbar is created again).
  UINT taskbar_created_message_;
  std::vector<std::string> events_;
};

#endif  // RUNNER_DESKTOP_PANE_H_
