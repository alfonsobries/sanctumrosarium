import SwiftUI
import WidgetKit

/// The mysteries of the day on the watch face, one tap from praying them.
@main
struct TodayComplication: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "app.sanctamaria.watch.today", provider: Provider()) { ComplicationView(entry: $0) }
      .configurationDisplayName(Text("home.today"))
      .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
  }
}

struct Entry: TimelineEntry {
  let date: Date
  let title: String
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry { entry(Date()) }
  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(entry(Date())) }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    let calendar = Calendar.current
    let start = calendar.startOfDay(for: Date())
    let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    completion(Timeline(entries: days.map(entry), policy: .atEnd))
  }

  private struct Week: Decodable {
    let weekdays: [String]
    let weekdaysWithoutLuminous: [String]
  }

  private struct Titles: Decodable {
    let setTitles: [String: String]
  }

  /// The watch app's own calendar and titles, read from the app that contains this.
  private func entry(_ date: Date) -> Entry {
    let content = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("content")
    func read<File: Decodable>(_ name: String) -> File? {
      (try? Data(contentsOf: content.appendingPathComponent("\(name).json")))
        .flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    }
    let shared = UserDefaults(suiteName: "group.app.sanctamaria")
    let luminous = shared?.object(forKey: "luminous") as? Bool ?? true
    let language = Bundle.main.preferredLocalizations.first == "en" ? "en-US" : "es-MX"
    guard let week: Week = read("rosary"), let titles: Titles = read(language) else {
      return Entry(date: date, title: "Rosarium")
    }
    let weekday = Calendar(identifier: .gregorian).component(.weekday, from: date) - 1
    let set = (luminous ? week.weekdays : week.weekdaysWithoutLuminous)[weekday]
    return Entry(date: date, title: titles.setTitles[set] ?? "Rosarium")
  }
}

struct ComplicationView: View {
  @Environment(\.widgetFamily) private var family
  let entry: Entry

  var body: some View {
    Group {
      switch family {
      case .accessoryInline: Text(entry.title)
      case .accessoryCorner:
        Image("Rosary").font(.title2).widgetAccentable().widgetLabel { Text(entry.title) }
      case .accessoryRectangular:
        HStack(spacing: 8) {
          Image("Rosary").font(.title2).widgetAccentable()
          VStack(alignment: .leading) {
            Text("home.today").font(.footnote).foregroundStyle(.secondary)
            Text(entry.title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
          }
          Spacer(minLength: 0)
        }
      default:
        ZStack {
          AccessoryWidgetBackground()
          Image("Rosary").font(.title2).widgetAccentable()
        }
        .accessibilityLabel(entry.title)
      }
    }
    .containerBackground(.clear, for: .widget)
    .widgetURL(URL(string: "sanctamaria://pray"))
  }
}
