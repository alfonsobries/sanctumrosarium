import RosaryKit
import SwiftUI

/// One leaf of the prayer: which mystery, a note for those learning, and the words.
struct StepPage: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.verticalSizeClass) private var height
  let prayer: PrayerModel
  let index: Int

  private var step: Step { prayer.steps[index] }
  private var textSize: Settings.TextSize { app.settings.textSize }

  var body: some View {
    FillingScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if !step.isAnnouncement, let id = prayer.mysteryID(of: step), let mystery = app.content.mystery(id) {
          HStack(spacing: 12) {
            if let artwork = theme.artwork(id) {
              ArtworkThumbnail(artwork: artwork).frame(width: 40, height: 40).clipShape(.circle)
            }
            Text(Copy.ordinal(of: mystery)).text(.eyebrow, theme.accent)
          }
          .padding(.bottom, 8)
        }
        if app.settings.guided, let note = prayer.steps.guideNote(at: index) {
          Text(Copy.guide(note)).text(.scripture(16, italic: true)).foregroundStyle(theme.rubric)
        }
        if index == prayer.position, prayer.isListening, app.player.status == .interrupted {
          Label(.prayInterrupted, systemImage: "pause.circle").text(.footnote, theme.accent)
        }
        if step.prayer != nil {
          Text(Copy.heading(step, book: app.book(app.readingLocale), content: app.content)).text(.eyebrow)
            .accessibilityAddTraits(.isHeader)
        }
        words
      }
      .readableWidth()
      .padding(.horizontal, 24)
      .padding(.vertical, 12)
      // A mystery and its image sit in the middle; the words start at the top.
      .frame(maxHeight: .infinity, alignment: step.isAnnouncement ? .center : .top)
      .contentShape(.rect)
      .onTapGesture { prayer.advance() }
    }
    .scrollIndicators(.hidden)
    .scrollEdgeEffectStyle(.soft, for: .top)
  }

  @ViewBuilder private var words: some View {
    let locale = prayer.plan.locale
    switch step.kind {
    case let .announce(id): announcement(id, locale)
    case let .reading(_, reading):
      let passage = app.passage(reading.ref, in: locale)
      let ref = passage?.displayRef ?? reading.ref
      Text(
        reading.evangelist.map { "\(String(localized: .prayReadingFrom(Copy.evangelist($0)))) · \(ref)" } ?? ref
      )
      .text(.eyebrow, theme.rubric)
      Text(passage?.text ?? reading.book).text(.prayer(textSize, delta: -2))
    case .prayer(.litanyOfLoreto):
      LitanyText(pairs: prayer.book.litany.map { ($0.call, $0.response) }, role: .prayer(textSize, delta: -3), italic: .prayer(textSize, delta: -3, italic: true))
    case let .prayer(id):
      if let text = prayer.book.prayer(id) {
        PrayerLines(prayer: text, size: textSize)
      }
    }
  }

  private func announcement(_ id: String, _ locale: PrayerLocale) -> some View {
    VStack(spacing: 24) {
      if let artwork = theme.artwork(id) {
        ArtworkFrame(artwork: artwork)
          // An open iPhone Duo is roomy and short: its title takes one line, so the image takes more.
          .containerRelativeFrame([.vertical]) { length, _ in
            length * (width == .regular && height == .regular && length < 600 ? 0.6 : 0.52)
          }
      }
      VStack(spacing: 8) {
        if let mystery = app.content.mystery(id) {
          Text(Copy.ordinal(of: mystery)).text(.eyebrow, theme.accent)
          Text(mystery.title(in: locale)).text(.prayer(textSize, delta: 4)).multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
        }
      }
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity)
  }
}

/// A prayer line by line; the part the others answer is set apart in italics.
struct PrayerLines: View {
  @Environment(\.theme) private var theme
  let prayer: Prayer
  let size: Settings.TextSize

  var body: some View {
    let split = prayer.responseFrom ?? prayer.lines.count
    VStack(alignment: .leading, spacing: 4) {
      ForEach(prayer.lines.indices, id: \.self) { index in
        let isResponse = index >= split
        line(index)
          // The large initial needs a taller line than the rest.
          .lineHeight(theme.skin.dropCap && index == 0 ? .leading(increase: 2) : nil)
          .lineSpacing(theme.skin.dropCap && index == 0 ? 6 : 0)
          .padding(.bottom, theme.skin.dropCap && index == 0 ? 4 : 0)
          .text(.prayer(size, italic: isResponse))
          .foregroundStyle(isResponse ? theme.muted : theme.foreground)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func line(_ index: Int) -> Text {
    let text = prayer.lines[index]
    guard theme.skin.dropCap, index == 0 else {
      return Text(text)
    }
    let initial = Text(text.prefix(1)).font(.custom(theme.skin.fonts.display, size: 35, relativeTo: .body))
      .foregroundStyle(theme.rubric)
    return Text("\(initial)\(Text(text.dropFirst()))")
  }
}

struct LitanyText: View {
  @Environment(\.theme) private var theme
  let pairs: [(call: String, response: String?)]
  let role: TextRole
  let italic: TextRole

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(pairs.indices, id: \.self) { index in
        VStack(alignment: .leading, spacing: 0) {
          Text(pairs[index].call).text(role)
          if let response = pairs[index].response {
            Text(response).text(italic).foregroundStyle(theme.muted)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
