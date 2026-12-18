// Spike S5: the iOS home screen widget extension (WidgetKit + SwiftUI).
// Owns the widget's timeline and its view. For the spike it shows a fixed sample board;
// the real widget shows the last board image, updated after a drawing pause (plan section 5, widget rules).
// Built with the Runner app; the target is added by .github/scripts/add_ios_widget_target.rb.

import SwiftUI
import WidgetKit

/// One moment of the widget: when it was made.
struct BoardEntry: TimelineEntry {
  let date: Date
}

/// Gives WidgetKit the entries to show. No periodic refresh: the app asks for
/// a reload when a new board image exists (iOS budgets widget refreshes).
struct BoardProvider: TimelineProvider {
  func placeholder(in context: Context) -> BoardEntry {
    BoardEntry(date: Date())
  }

  func getSnapshot(in context: Context, completion: @escaping (BoardEntry) -> Void) {
    completion(BoardEntry(date: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<BoardEntry>) -> Void) {
    completion(Timeline(entries: [BoardEntry(date: Date())], policy: .never))
  }
}

/// Draws a sample board: two lines in two people's colors, and the time.
struct BoardWidgetView: View {
  let entry: BoardEntry

  var body: some View {
    ZStack(alignment: .bottomLeading) {
      Canvas { context, size in
        var red = Path()
        red.move(to: CGPoint(x: size.width * 0.1, y: size.height * 0.7))
        red.addCurve(
          to: CGPoint(x: size.width * 0.9, y: size.height * 0.3),
          control1: CGPoint(x: size.width * 0.3, y: size.height * 0.1),
          control2: CGPoint(x: size.width * 0.6, y: size.height * 0.9))
        context.stroke(red, with: .color(Color(red: 0.90, green: 0.23, blue: 0.18)), lineWidth: 8)

        var blue = Path()
        blue.move(to: CGPoint(x: size.width * 0.2, y: size.height * 0.2))
        blue.addQuadCurve(
          to: CGPoint(x: size.width * 0.8, y: size.height * 0.8),
          control: CGPoint(x: size.width * 0.9, y: size.height * 0.1))
        context.stroke(blue, with: .color(Color(red: 0.12, green: 0.31, blue: 0.85)), lineWidth: 5)
      }
      Text(entry.date, style: .time)
        .font(.caption2)
        .foregroundStyle(.white)
        .padding(4)
        .background(Color.black.opacity(0.8))
    }
    .containerBackground(.white, for: .widget)
  }
}

/// The widget as the system sees it.
struct BoardWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "BoardWidget", provider: BoardProvider()) { entry in
      BoardWidgetView(entry: entry)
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
