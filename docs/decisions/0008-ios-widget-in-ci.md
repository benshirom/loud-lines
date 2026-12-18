# 0008: iOS app and WidgetKit widget built and tested only in GitHub's macOS CI

Date: 2026-12-18. Status: accepted for the spike; confirm at Gate A.

## Decision
- There is no Mac. iOS is built, run and screenshotted on GitHub's `macos-latest` runner (workflow `s5-ios-widget`).
- The widget is a WidgetKit extension in SwiftUI (`apps/client/ios/BoardWidget/`), target `BoardWidget`,
  bundle id `com.benshirom.loudlines.BoardWidget`, iOS 17+. The Runner project keeps the target (added once by
  `.github/scripts/add_ios_widget_target.rb` and committed), so every iOS build compiles the widget.
- A UI test (`apps/client/ios/WidgetUITests/`, target added in CI by `add_ios_widget_uitest.rb`) drives the
  simulator's home screen to add the widget and takes screenshots.
- No signing and no Apple account: simulator only. A real iPhone and TestFlight wait for the paid
  Apple account (Gate B).

## Measured (spike S5, 2026-12-18)
| Check | Result | Evidence |
|---|---|---|
| App + widget extension build in CI | pass (run 50203243605) | CI log |
| Extension is inside the app with the WidgetKit extension point | pass | `appex.txt` in the run artifact |
| App runs in the simulator (iPhone 16e, iOS 26.2) | pass, screenshot | `docs/evidence/phase-1/s5-ios-app.png` |
| iOS registers the widget (`pluginkit`) | pass | `widget-registration.txt` in the run artifact |
| iOS draws the widget (gallery preview, real WidgetKit rendering) | pass, screenshot | `docs/evidence/phase-1/s5-ios-widget-gallery.png` (run 50206310640) |
| Widget placed on the home screen | **not verified**: 3 UI test runs failed (see below) | `s5-ios-gallery-no-results.png` |

## Limits
- The widget shows a fixed sample board. Loading the real board image (App Group shared file) and refreshing it
  after a drawing pause are Phase 5 work.
- The UI test depends on SpringBoard labels, which change between iOS versions. It is evidence for the spike,
  not a test to keep in every CI run.
- macOS runner minutes cost more; this workflow runs only when iOS files change.

## The home screen UI test: stopped after 3 failed attempts (fix loop, PLAN section 7)
1. Build error: the UI test target had no product name. Fixed.
2. Reached the widget page (iOS drew our widget there), but could not tap "Add Widget" (label holds an icon). Fixed.
3. The widget gallery search returned "No Results for Loud Lines", although run 2 found it with the same code.
   The gallery indexes new widgets at its own pace, so this test is flaky by nature.

Two other designs:
- **A. Snapshot test of the widget view.** Render `BoardWidgetView` to a PNG inside a normal XCTest
  (`ImageRenderer`), at the widget sizes, and compare it with a stored image. Deterministic and fast, and it
  catches layout breaks. It does not prove the system can place the widget.
- **B. Keep driving SpringBoard**, with retries until the gallery lists the widget. Proves placement, but stays
  flaky and breaks when iOS changes its labels.

**Chosen: A** for Phase 5 CI. For Gate A the evidence is: the widget builds, iOS registers it, and iOS itself
draws it in the gallery (`s5-ios-widget-gallery.png`). Placing it on a real home screen is checked on a real
iPhone once there is an Apple account (Gate B). The `s5-ios-widget` workflow still runs the UI test and is
expected to fail sometimes; it is not a required check. I did not weaken it to make it pass.
