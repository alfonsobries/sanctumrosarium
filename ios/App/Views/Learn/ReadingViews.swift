import RosaryKit
import SwiftUI

struct MysteryView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  let mystery: Mystery
  @State private var ref = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        let artwork = theme.artwork(mystery.id)
        if let artwork {
          ArtworkFrame(artwork: artwork).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(Copy.ordinal(of: mystery)).text(.eyebrow)
          Text(mystery.title(in: app.readingLocale)).text(.display).accessibilityAddTraits(.isHeader)
          if let artwork {
            Text("\(artwork.artist), \(artwork.title)").text(.caption)
          }
        }
        if mystery.readings.count > 1 {
          Picker(.prayReading, selection: $ref) {
            ForEach(mystery.readings, id: \.ref) { reading in
              Text(reading.evangelist.map(Copy.evangelist) ?? passage(reading.ref)?.displayRef ?? reading.ref)
                .tag(reading.ref)
            }
          }
          .pickerStyle(.segmented)
        }
        if let passage = passage(ref) {
          VStack(alignment: .leading, spacing: 12) {
            Text(passage.displayRef).text(.eyebrow).foregroundStyle(theme.rubric)
            Text(passage.text).text(.scripture(20)).textSelection(.enabled)
          }
        }
      }
      .padding(20)
      .readableWidth()
    }
    .background { Page() }
    .navigationTitle(Copy.setShort(mystery.set))
    .navigationBarTitleDisplayMode(.inline)
    .onAppear { ref = ref.isEmpty ? mystery.readings.first?.ref ?? "" : ref }
  }

  private func passage(_ ref: String) -> Passage? { app.passage(ref, in: app.readingLocale) }
}

struct PrayerTextView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  let id: PrayerID
  @State private var chosen: PrayerLocale?

  private var available: [PrayerLocale] {
    [app.readingLocale == .spain ? .spain : .mexico, .english, .latin].filter { app.book($0).prayer(id) != nil }
  }

  private var locale: PrayerLocale {
    chosen ?? (available.contains(app.readingLocale) ? app.readingLocale : available.first ?? .mexico)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        if available.count > 1 {
          Picker(.optionsLanguage, selection: Binding(get: { locale }, set: { chosen = $0 })) {
            ForEach(available, id: \.self) { Text(Copy.ownName($0)).tag($0) }
          }
          .pickerStyle(.segmented)
        }
        if let prayer = app.book(locale).prayer(id) {
          Text(prayer.title).text(.title).accessibilityAddTraits(.isHeader)
          if id == .litanyOfLoreto {
            LitanyText(pairs: app.book(locale).litany.map { ($0.call, $0.response) }, role: .scripture(19), italic: .scripture(19, italic: true))
          } else {
            PrayerLines(prayer: prayer, size: .regular).textSelection(.enabled)
          }
          if prayer.responseFrom != nil {
            Text(.guideResponse).text(.scripture(15, italic: true)).foregroundStyle(theme.rubric)
          }
          Link(destination: prayer.source.url) {
            Text("\(String(localized: .learnSource)): \(prayer.source.publisher), \(prayer.source.title)")
              .text(.caption).multilineTextAlignment(.leading)
          }
        }
      }
      .padding(20)
      .readableWidth()
    }
    .background { Page() }
    .navigationTitle(app.book(app.readingLocale).prayer(id)?.title ?? "")
    .navigationBarTitleDisplayMode(.inline)
  }
}

struct PromisesView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme

  var body: some View {
    ScrollView {
      if let promises = try? app.content.learn(language: AppModel.interfaceLanguage).promises {
        VStack(alignment: .leading, spacing: 28) {
          VStack(alignment: .leading, spacing: 12) {
            Text(.learnPiousTradition).text(.caption).foregroundStyle(theme.rubric)
              .padding(.horizontal, 12).padding(.vertical, 4)
              .overlay { Capsule().stroke(theme.rubric) }
            Text(promises.intro).text(.body)
          }
          VStack(alignment: .leading, spacing: 20) {
            ForEach(promises.promises) { promise in
              HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(promise.n, format: .number).text(.footnote).fontWeight(.semibold).monospacedDigit()
                  .foregroundStyle(theme.accent).frame(minWidth: 22, alignment: .trailing)
                Text(promise.text).text(.scripture(18)).textSelection(.enabled)
              }
              .accessibilityElement(children: .combine)
            }
          }
          .padding(20)
          .frame(maxWidth: .infinity, alignment: .leading)
          .card()
          VStack(alignment: .leading, spacing: 16) {
            Text(.learnHowToRead).text(.eyebrow)
            ForEach(promises.understanding) { note in
              VStack(alignment: .leading, spacing: 4) {
                Text(note.text).text(.callout)
                ForEach(note.sources, id: \.url) { source($0) }
              }
            }
          }
          VStack(alignment: .leading, spacing: 4) {
            Text(.learnSources).text(.eyebrow)
            ForEach(promises.sources, id: \.url) { source($0) }
          }
        }
        .padding(20)
        .readableWidth()
      }
    }
    .background { Page() }
    .navigationTitle(Text(.learnPromises))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func source(_ source: ContentSource) -> some View {
    Link(destination: source.url) {
      Text("\(source.publisher), \(source.title)").text(.caption).multilineTextAlignment(.leading)
    }
  }
}
