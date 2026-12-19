// Snapshot checks of the iOS widget's picture (Phase 5 step 11, decision 0008 design A), run in CI on a simulator.
// Renders BoardWidgetView at the widget sizes with ImageRenderer and reads pixels, and checks the image store's
// newer-only rule. Uses a temporary folder in place of the App Group folder.

import SwiftUI
import Testing
import UIKit

@testable import Runner

/// A solid PNG of one color.
private func solidPng(_ color: UIColor, size: CGSize = CGSize(width: 50, height: 80)) -> Data {
  UIGraphicsImageRenderer(size: size).image { context in
    color.setFill()
    context.fill(CGRect(origin: .zero, size: size))
  }.pngData()!
}

/// The RGB color of one pixel of [image], 0...255 each.
private func pixel(_ image: CGImage, x: Int, y: Int) -> (Int, Int, Int) {
  var data = [UInt8](repeating: 0, count: 4)
  let context = CGContext(
    data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
  return (Int(data[0]), Int(data[1]), Int(data[2]))
}

/// Renders the widget view at [size] (points, scale 1).
@MainActor
private func render(_ view: BoardWidgetView, size: CGSize) -> CGImage {
  let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
  renderer.scale = 1
  return renderer.cgImage!
}

private func temporaryStore() -> BoardImageStore {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return BoardImageStore(directory: folder)
}

/// Widget sizes of an iPhone (small and medium families, points).
private let widgetSizes = [CGSize(width: 170, height: 170), CGSize(width: 364, height: 170)]

struct BoardWidgetSnapshotTests {
  @Test @MainActor func savedImageFillsTheWidget() {
    let store = temporaryStore()
    #expect(store.save(png: solidPng(.red), board: "b1", number: 1, seq: 3))
    for size in widgetSizes {
      let picture = render(BoardWidgetView(image: store.latestImage()), size: size)
      let center = pixel(picture, x: picture.width / 2, y: picture.height / 2)
      let corner = pixel(picture, x: 2, y: 2)
      #expect(center.0 > 200 && center.1 < 60 && center.2 < 60, "center is red at \(size): \(center)")
      #expect(corner.0 > 200 && corner.1 < 60, "the image reaches the corner at \(size): \(corner)")
    }
  }

  @Test @MainActor func noImageShowsPaper() {
    for size in widgetSizes {
      let picture = render(BoardWidgetView(image: temporaryStore().latestImage()), size: size)
      let corner = pixel(picture, x: 2, y: 2)
      // Paper is #F2EBDD.
      #expect(abs(corner.0 - 0xF2) < 6 && abs(corner.1 - 0xEB) < 6 && abs(corner.2 - 0xDD) < 6, "paper at \(size): \(corner)")
    }
  }

  @Test func olderImageOfTheSameBoardIsNotSaved() {
    let store = temporaryStore()
    #expect(store.save(png: solidPng(.blue), board: "b1", number: 2, seq: 5))
    #expect(!store.save(png: solidPng(.red), board: "b1", number: 2, seq: 4), "older seq")
    #expect(!store.save(png: solidPng(.red), board: "b1", number: 1, seq: 9), "older page")
    #expect(!store.save(png: solidPng(.red), board: "b1", number: 2, seq: 5), "same image again")
    #expect(store.save(png: solidPng(.red), board: "b2", number: 1, seq: 1), "another board is the newest image")
    #expect(!store.save(png: Data([1, 2, 3]), board: "b3", number: 1, seq: 1), "not a picture")
  }

  @Test func clearForgetsTheImage() {
    let store = temporaryStore()
    store.save(png: solidPng(.red), board: "b1", number: 1, seq: 1)
    store.clear()
    #expect(store.latestImage() == nil)
  }
}
