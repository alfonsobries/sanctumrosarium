import RosaryKit
import SwiftUI

struct AuxiliumView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  @State private var reading: UUID?

  private var isReading: Bool { reading != nil && app.player.queue == reading }

  private var day: LocalDate { app.today }
  private var dayName: String { day.noon.formatted(.dateTime.weekday(.wide)) }

  var body: some View {
    let locale = app.settings.prayerLocale
    let sections = (try? app.content.auxilium(in: locale).sections(on: day.weekday)) ?? []
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 36) {
          VStack(alignment: .leading, spacing: 4) {
            Text(.auxiliumToday).text(.eyebrow)
            Text(dayName.capitalizedFirst).text(.title).accessibilityAddTraits(.isHeader)
          }
          ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
            let isCurrent = isReading && app.player.index == index
            VStack(alignment: .leading, spacing: 12) {
              Button { read(sections, from: index) } label: {
                Text(title(section)).text(.eyebrow, isCurrent ? theme.accent : theme.rubric)
                  .frame(minHeight: 44, alignment: .leading).contentShape(.rect)
              }
              .buttonStyle(.plain)
              ForEach(section.blocks.indices, id: \.self) { AuxiliumBlock(block: section.blocks[$0], locale: locale) }
            }
            .padding(.leading, 14)
            .overlay(alignment: .leading) { if isCurrent { theme.accent.frame(width: 2) } }
            .padding(.leading, -14)
            .id(index)
          }
        }
        .readableWidth()
        .padding(24)
      }
      .scrollEdgeEffectStyle(.soft, for: .bottom)
      .onChange(of: app.player.index) {
        if isReading {
          withAnimation(reducesMotion ? nil : .smooth) { proxy.scrollTo(app.player.index, anchor: .top) }
        }
      }
    }
    .background { Page() }
    .navigationTitle(Text(.auxiliumTitle))
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaBar(edge: .bottom) {
      if Media.Pack.auxilium(locale) != nil {
        MainButton(title: isReading && app.player.isPlaying ? .auxiliumPause : .auxiliumListen) {
          if isReading {
            app.player.toggle()
          } else {
            read(sections, from: 0)
          }
        }
        .frame(maxWidth: 260)
        .padding(.bottom, 8)
      }
    }
    .onDisappear {
      if isReading {
        app.player.stop()
      }
    }
  }

  private func title(_ section: Auxilium.Section) -> String {
    section.day == nil
      ? Copy.auxiliumSection(section.id) : String(localized: .auxiliumDayTitle(dayName)).capitalizedFirst
  }

  private func read(_ sections: [Auxilium.Section], from index: Int) {
    if isReading {
      return app.player.skip(to: index)
    }
    let settings = app.settings
    guard let pack = Media.Pack.auxilium(settings.prayerLocale), let rosary = Media.Pack.rosary(settings.prayerLocale),
      let queue = buildQueue(
        sections: sections, manifest: pack.manifest, rosary: rosary.manifest,
        timing: QueueTiming(pauseSeconds: settings.pauseSeconds))
    else {
      return
    }
    let steps = zip(sections, queue).map { section, entry in
      RosaryStep(
        id: entry.id, title: title(section), subtitle: nil,
        parts: entry.parts.map { part in
          RosaryPart(
            url: part.file.flatMap { pack.url($0) ?? rosary.url($0) } ?? Media.silence,
            gapAfter: Double(part.gapAfterMs) / 1000)
        })
    }
    app.player.onStep = nil
    app.player.onEnd = { [player = app.player] in player.stop() }
    reading = app.player.start(
      steps, at: index, rate: settings.rate,
      nowPlaying: RosaryNowPlaying(
        album: String(localized: .auxiliumToday), artist: String(localized: .auxiliumTitle), artworkURL: nil))
  }
}

private struct AuxiliumBlock: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  let block: Auxilium.Block
  let locale: PrayerLocale

  private var role: TextRole { .prayer(app.settings.textSize, delta: -3) }

  var body: some View {
    switch block {
    case let .versicle(call, response):
      VStack(alignment: .leading, spacing: 4) {
        marked("℣.", call)
        marked("℟.", response)
      }
    case let .text(text, isLead, response):
      VStack(alignment: .leading, spacing: 4) {
        if isLead {
          Text(text).text(.prayer(app.settings.textSize, delta: -3, italic: true)).foregroundStyle(theme.rubric)
        } else {
          Text(text).text(role)
        }
        if let response {
          marked("℟.", response)
        }
      }
    case let .litany(items):
      LitanyText(
        pairs: items.map { ($0.call, $0.response) }, role: role,
        italic: .prayer(app.settings.textSize, delta: -3, italic: true))
    case let .prayer(id):
      if let prayer = app.book(locale).prayer(id) {
        PrayerLines(prayer: prayer, size: app.settings.textSize)
      }
    }
  }

  private func marked(_ mark: String, _ text: String) -> some View {
    Text("\(Text(mark).foregroundStyle(theme.rubric)) \(text)").text(role)
  }
}
