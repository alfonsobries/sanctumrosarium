import CoreText
import RosaryKit
import SwiftUI
import WidgetKit

/// Today's mysteries and the way in. Never what was prayed, nor how much.
struct TodayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "app.sanctamaria.today", provider: TodayProvider()) { TodayWidgetView(entry: $0) }
      .configurationDisplayName("system.todayName")
      .description("system.todayDescription")
      .supportedFamilies([
        .systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular,
      ])
  }
}

nonisolated struct TodayEntry: TimelineEntry {
  let date: Date
  let set: MysterySet
  let titles: [String]
  let skin: Skin
  let image: UIImage?
}

nonisolated struct TodayProvider: TimelineProvider {
  func placeholder(in context: Context) -> TodayEntry { entries([Date()], context)[0] }

  func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
    completion(entries([Date()], context)[0])
  }

  /// A week ahead, one entry per day: the calendar decides, so nothing else wakes it up.
  func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
    let calendar = Calendar.current
    let start = calendar.startOfDay(for: Date())
    let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    completion(Timeline(entries: entries(days, context), policy: .atEnd))
  }

  /// A widget is closed when it takes much memory: each image is read once, at the size shown.
  private func entries(_ dates: [Date], _ context: Context) -> [TodayEntry] {
    let state = WidgetState.load()
    let content = try? RosaryContent(directory: Media.content)
    let locale = Interface.readingLocale(state.prayerLocale)
    let skin = Skin[state.skin]
    let pixels = [.systemSmall: 480, .systemMedium: 420, .systemLarge: 700][context.family]
    var images: [MysterySet: UIImage] = [:]
    return dates.map { date in
      let set = MysterySet.of(LocalDate(date), luminous: state.luminous)
      let mysteries = content?.mysteries(of: set) ?? []
      if images[set] == nil, let pixels, let style = skin.artwork, let first = mysteries.first {
        images[set] = Artwork.of(first.id, style: style).flatMap { ImageStore.decode(Media.mystery($0), pixels: pixels) }
      }
      return TodayEntry(
        date: date, set: set, titles: mysteries.map { $0.title(in: locale) }, skin: skin, image: images[set])
    }
  }
}

struct TodayWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme
  @Environment(\.widgetRenderingMode) private var rendering
  let entry: TodayEntry

  private var theme: Theme { Theme(skin: entry.skin, isDark: scheme == .dark) }

  var body: some View {
    content
      .environment(\.theme, theme)
      .containerBackground(for: .widget) { theme.background }
      .widgetURL(URL(string: "sanctamaria://today"))
  }

  @ViewBuilder private var content: some View {
    switch family {
    case .accessoryInline: Label(Copy.set(entry.set), image: "Rosary")
    case .accessoryCircular:
      ZStack {
        AccessoryWidgetBackground()
        VStack(spacing: 0) {
          Image("Rosary")
          Text(Copy.setShort(entry.set)).font(.system(size: 10, weight: .medium)).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(4)
      }
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        Label(Copy.set(entry.set), image: "Rosary").font(.headline).widgetAccentable()
        Text(entry.titles.first ?? "").font(.footnote).lineLimit(2)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    case .systemSmall: small
    default: wide
    }
  }

  private var small: some View {
    VStack(alignment: .leading, spacing: 8) {
      picture.clipShape(.rect(cornerRadius: min(theme.skin.radius, 14)))
      Text(Copy.set(entry.set)).font(font(17)).foregroundStyle(theme.foreground).lineLimit(2).minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  private var wide: some View {
    let layout = family == .systemLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
    return layout {
      if entry.image != nil {
        picture.frame(maxWidth: family == .systemLarge ? .infinity : 116)
          .clipShape(.rect(cornerRadius: min(theme.skin.radius, 14)))
      }
      VStack(alignment: .leading, spacing: 3) {
        Text(Copy.set(entry.set)).font(font(family == .systemLarge ? 24 : 17)).foregroundStyle(theme.foreground)
          .lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 2)
        ForEach(Array(entry.titles.enumerated()), id: \.offset) { index, title in
          Text("\(index + 1)  \(title)").font(family == .systemLarge ? .callout : .caption)
            .foregroundStyle(theme.muted).lineLimit(1).minimumScaleFactor(0.85)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(maxHeight: .infinity)
  }

  @ViewBuilder private var picture: some View {
    if let image = entry.image {
      Color.clear.overlay {
        Image(uiImage: image).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill()
      }
      .clipped()
      .accessibilityHidden(true)
    } else {
      Image("Rosary").font(.largeTitle).foregroundStyle(theme.accent)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private func font(_ size: CGFloat) -> Font {
    Fonts.register()
    return .custom(theme.skin.fonts.display, size: size, relativeTo: .headline)
  }
}

/// The app's typefaces, read from the app that contains the widgets.
private enum Fonts {
  private static let registered: Void = {
    let files = (try? FileManager.default.contentsOfDirectory(at: Media.fonts, includingPropertiesForKeys: nil)) ?? []
    CTFontManagerRegisterFontURLs(files.filter { $0.pathExtension == "ttf" } as CFArray, .process, true, nil)
  }()

  static func register() { registered }
}
