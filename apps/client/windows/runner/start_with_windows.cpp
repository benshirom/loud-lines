// "Start with Windows" for the pane (Phase 5 step 8): off by default, turned on only from the tray menu.
// Owns the one value under HKCU\Software\Microsoft\Windows\CurrentVersion\Run for this app.
// Used by TrayIcon.

#include "start_with_windows.h"

#include <windows.h>

#include <string>

namespace start_with_windows {

namespace {

constexpr wchar_t kRunKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kValueName[] = L"LoudLines";

// The full path of this exe, in quotes (the path may have spaces).
std::wstring QuotedExePath() {
  std::wstring path(MAX_PATH, L'\0');
  for (;;) {
    DWORD length = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
    if (length == 0) return L"";
    if (length < path.size()) {
      path.resize(length);
      break;
    }
    path.resize(path.size() * 2);
  }
  return L"\"" + path + L"\"";
}

}  // namespace

bool IsOn() {
  DWORD size = 0;
  return RegGetValueW(HKEY_CURRENT_USER, kRunKey, kValueName, RRF_RT_REG_SZ, nullptr, nullptr,
                      &size) == ERROR_SUCCESS;
}

bool Set(bool on) {
  if (!on) {
    LSTATUS status = RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kValueName);
    return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
  }
  const std::wstring command = QuotedExePath();
  if (command.empty()) return false;
  return RegSetKeyValueW(HKEY_CURRENT_USER, kRunKey, kValueName, REG_SZ, command.c_str(),
                         static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

}  // namespace start_with_windows
