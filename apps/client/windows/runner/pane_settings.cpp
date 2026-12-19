// Reads and writes the pane settings file (%LOCALAPPDATA%\LoudLines\pane.txt): mode, place and size.
// Owns the file format and safe saving (temp file, then replace). Used by DesktopPane (desktop_pane.cpp).

#include "pane_settings.h"

#include <windows.h>
#include <shlobj.h>

#include <algorithm>
#include <fstream>
#include <sstream>

namespace {

// The settings folder; empty when the system gives none.
std::wstring SettingsFolder() {
  PWSTR base = nullptr;
  std::wstring folder;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &base))) {
    folder = std::wstring(base) + L"\\LoudLines";
  }
  CoTaskMemFree(base);
  return folder;
}

// Reads a whole number, or keeps the old value when the text is not one.
int ReadInt(const std::string& text, int fallback) {
  try {
    size_t used = 0;
    const int value = std::stoi(text, &used);
    return used == text.size() ? value : fallback;
  } catch (...) {
    return fallback;
  }
}

}  // namespace

PaneSettings PaneSettings::Load() {
  PaneSettings settings;
  const std::wstring folder = SettingsFolder();
  if (folder.empty()) return settings;
  std::ifstream file(folder + L"\\pane.txt");
  std::string line;
  while (std::getline(file, line)) {
    const size_t eq = line.find('=');
    if (eq == std::string::npos) continue;
    const std::string key = line.substr(0, eq);
    const std::string value = line.substr(eq + 1);
    if (key == "mode" && (value == "desktop" || value == "pinned" || value == "normal")) {
      settings.mode = value;
    } else if (key == "left") {
      settings.left = ReadInt(value, settings.left);
    } else if (key == "top") {
      settings.top = ReadInt(value, settings.top);
    } else if (key == "width") {
      settings.width = ReadInt(value, settings.width);
    } else if (key == "height") {
      settings.height = ReadInt(value, settings.height);
    } else if (key == "placed") {
      settings.placed = value == "1";
    }
  }
  // A broken file must not make a tiny or giant pane.
  settings.width = std::clamp(settings.width, 240, 4000);
  settings.height = std::clamp(settings.height, 300, 4000);
  return settings;
}

bool PaneSettings::Save() const {
  const std::wstring folder = SettingsFolder();
  if (folder.empty()) return false;
  CreateDirectoryW(folder.c_str(), nullptr);
  // Write a new file and swap it in, so a crash never leaves half a file.
  const std::wstring path = folder + L"\\pane.txt";
  const std::wstring temp = path + L".tmp";
  {
    std::ofstream file(temp, std::ios::trunc);
    if (!file) return false;
    file << "mode=" << mode << "\nleft=" << left << "\ntop=" << top << "\nwidth=" << width
         << "\nheight=" << height << "\nplaced=" << (placed ? 1 : 0) << "\n";
    if (!file) return false;
  }
  return MoveFileExW(temp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING) != 0;
}
