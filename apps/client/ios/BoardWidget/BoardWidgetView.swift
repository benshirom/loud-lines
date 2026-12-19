// The iOS widget's picture and where it comes from (Phase 5 step 11, decision 0008 design A): the last board image
// the app saved in the shared App Group folder, or a "waiting" page. Owns the image file, its newer-only rule and
// the view. Compiled into the widget extension and into the Runner app (the app saves, RunnerTests renders the view).

import SwiftUI
import UIKit

/// The last board image, kept in the App Group folder the app and the widget share.
struct BoardImageStore {
  static let appGroup = "group.com.benshirom.loudlines"

  /// The shared folder, or nil when the build has no App Group (then nothing is kept).
  let directory: URL?

  init(directory: URL?) {
    self.directory = directory
  }

  /// The store in the App Group folder.
  static var shared: BoardImageStore {
    BoardImageStore(
      directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup))
  }

  private var imageURL: URL? { directory?.appendingPathComponent("board.png") }
  private var infoURL: URL? { directory?.appendingPathComponent("board.txt") }

  /// The saved image, if there is one.
  func latestImage() -> UIImage? {
    guard let url = imageURL, let data = try? Data(contentsOf: url) else { return nil }
    return UIImage(data: data)
  }

  /// Forgets the image (sign-out: the widget must not keep showing a board).
  func clear() {
    for url in [imageURL, infoURL].compactMap({ $0 }) {
      try? FileManager.default.removeItem(at: url)
    }
  }

  /// Saves [png] for [board] unless an image of the same board that is newer, or as new, is already there.
  /// Returns true when it was saved.
  @discardableResult
  func save(png: Data, board: String, number: Int, seq: Int) -> Bool {
    guard let imageURL, let infoURL, UIImage(data: png) != nil else { return false }
    if let info = try? String(contentsOf: infoURL, encoding: .utf8) {
      let parts = info.split(separator: " ").map(String.init)
      if parts.count == 3, parts[0] == board, let oldNumber = Int(parts[1]), let oldSeq = Int(parts[2]),
        (oldNumber, oldSeq) >= (number, seq)
      {
        return false
      }
    }
    do {
      try png.write(to: imageURL, options: .atomic)
      try "\(board) \(number) \(seq)".write(to: infoURL, atomically: true, encoding: .utf8)
      return true
    } catch {
      return false
    }
  }
}

/// Paper and ink of the app (lib/ui/ink.dart).
enum WidgetInk {
  static let paper = Color(red: 0xF2 / 255, green: 0xEB / 255, blue: 0xDD / 255)
  static let ink = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x14 / 255)
}

/// The widget's picture: the board image filling the widget, or a short "waiting" text on paper.
struct BoardWidgetView: View {
  let image: UIImage?

  var body: some View {
    Group {
      if let image {
        Image(uiImage: image)
          .resizable()
          .aspectRatio(contentMode: .fill)
      } else {
        Text("Waiting for the first drawing")
          .font(.caption)
          .multilineTextAlignment(.center)
          .foregroundStyle(WidgetInk.ink)
          .padding(8)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(WidgetInk.paper)
  }
}
