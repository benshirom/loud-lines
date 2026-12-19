// The iOS home screen widget extension (WidgetKit + SwiftUI), Phase 5 step 11.
// Owns the widget's timeline: it shows the last board image the app saved in the App Group folder
// (BoardWidgetView.swift). No push on iOS yet (needs the paid Apple account, Gate B): the app reloads the widget
// when it saves a new image. Built with the Runner app; the target is added by .github/scripts/add_ios_widget_target.rb.

import SwiftUI
import WidgetKit

/// One moment of the widget: when it was made and the image to show.
struct BoardEntry: TimelineEntry {
  let date: Date
  let image: UIImage?
}

/// Gives WidgetKit the entries to show. No periodic refresh: the app asks for
/// a reload when a new board image exists (iOS budgets widget refreshes).
struct BoardProvider: TimelineProvider {
  func placeholder(in context: Context) -> BoardEntry {
    BoardEntry(date: Date(), image: nil)
  }

  func getSnapshot(in context: Context, completion: @escaping (BoardEntry) -> Void) {
    completion(BoardEntry(date: Date(), image: BoardImageStore.shared.latestImage()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<BoardEntry>) -> Void) {
    let entry = BoardEntry(date: Date(), image: BoardImageStore.shared.latestImage())
    completion(Timeline(entries: [entry], policy: .never))
  }
}

/// The widget as the system sees it.
struct BoardWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "BoardWidget", provider: BoardProvider()) { entry in
      BoardWidgetView(image: entry.image)
        .containerBackground(WidgetInk.paper, for: .widget)
    }
    .configurationDisplayName("Loud Lines")
    .description("Your shared board.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

/// Entry point of the extension.
@main
struct BoardWidgetBundle: WidgetBundle {
  var body: some Widget {
    BoardWidget()
  }
}
