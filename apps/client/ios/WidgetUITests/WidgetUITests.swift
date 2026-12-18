// Spike S5: a UI test that adds the Loud Lines widget to the simulator's home screen,
// so CI can take a screenshot of the widget really running (docs/PLAN.md section 10, S5).
// It drives the system home screen (SpringBoard); labels can change between iOS versions,
// so each step tries the known names and attaches a screenshot.

import XCTest

final class WidgetUITests: XCTestCase {
  private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  /// Adds the widget to the home screen and leaves it there.
  func testAddWidgetToHomeScreen() throws {
    XCUIDevice.shared.press(.home)
    attach("1-home")

    // Long press an empty spot to start editing the home screen.
    springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
      .press(forDuration: 2.0)
    tapFirst(["Edit Home Screen"], timeout: 2)
    attach("2-editing")

    // iOS 18 and later: "Edit" opens a menu with "Add Widget". Older: a "+" button.
    if tapFirst(["Edit"], timeout: 3) {
      XCTAssertTrue(tapFirst(["Add Widget"], timeout: 5), "No 'Add Widget' in the Edit menu")
    } else {
      XCTAssertTrue(tapFirst(["Add Widget", "Add", "+"], timeout: 5), "No way to add a widget")
    }
    attach("3-gallery")

    let search = springboard.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 8), "No widget search field")
    search.tap()
    search.typeText("Loud Lines")
    attach("4-search")

    // The search result for our app.
    let result = springboard.cells.containing(.staticText, identifier: "Loud Lines").firstMatch
    if result.waitForExistence(timeout: 8) {
      result.tap()
    } else {
      XCTAssertTrue(tapFirst(["Loud Lines"], timeout: 3), "Loud Lines not found in the gallery")
    }
    attach("5-widget-page")

    // The big blue button's label also holds a "+" icon, so match by "contains".
    let addButton = springboard.buttons
      .matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget'")).firstMatch
    if addButton.waitForExistence(timeout: 8) && addButton.isHittable {
      addButton.tap()
    } else {
      // Last resort: the button sits at the bottom center of the sheet.
      springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
    }
    sleep(2)
    tapFirst(["Done"], timeout: 3)
    XCUIDevice.shared.press(.home)
    sleep(3)
    attach("6-widget-on-home")
  }

  /// Taps the first existing button or element with one of [labels]. Returns true if it tapped.
  @discardableResult
  private func tapFirst(_ labels: [String], timeout: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      for label in labels {
        let button = springboard.buttons[label]
        if button.exists && button.isHittable {
          button.tap()
          return true
        }
        let other = springboard.otherElements[label]
        if other.exists && other.isHittable {
          other.tap()
          return true
        }
      }
      usleep(300_000)
    } while Date() < deadline
    return false
  }

  /// Keeps a screenshot of the whole screen in the test result.
  private func attach(_ name: String) {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }
}
