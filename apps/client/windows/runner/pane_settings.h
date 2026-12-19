// Saves and loads where the pane was: position, its own logical size, and mode (Phase 5 step 7).
// Owns the small text file %LOCALAPPDATA%\LoudLines\pane.txt ("key=value" lines).
// Used by DesktopPane at start and after every move, resize or mode change.

#ifndef RUNNER_PANE_SETTINGS_H_
#define RUNNER_PANE_SETTINGS_H_

#include <optional>
#include <string>

// What the pane remembers between runs. Sizes are logical pixels (96 dpi), so a scale change
// never changes the pane's own size (spike S4 found the runner's suggested size distorts it).
struct PaneSettings {
  std::string mode = "desktop";
  int left = 0;       // physical screen pixels of the top-left corner
  int top = 0;
  int width = 400;    // logical pixels
  int height = 690;
  bool placed = false;  // false until the pane was placed once (then left/top mean something)

  // Reads the file; defaults when it is missing or broken.
  static PaneSettings Load();

  // Writes the file. Returns false when it could not be written (the pane keeps working).
  bool Save() const;
};

#endif  // RUNNER_PANE_SETTINGS_H_
