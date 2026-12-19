// "Start with Windows" for the pane (Phase 5 step 8): off by default, turned on only from the tray menu.
// Owns the one value under HKCU\Software\Microsoft\Windows\CurrentVersion\Run for this app.
// Used by TrayIcon.

#ifndef RUNNER_START_WITH_WINDOWS_H_
#define RUNNER_START_WITH_WINDOWS_H_

namespace start_with_windows {

// True when Windows will start this app at sign-in.
bool IsOn();

// Turns starting at sign-in on or off. Returns true when it worked.
bool Set(bool on);

}  // namespace start_with_windows

#endif  // RUNNER_START_WITH_WINDOWS_H_
