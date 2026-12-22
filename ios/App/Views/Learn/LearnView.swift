import RosaryKit
import SwiftUI

struct LearnView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.horizontalSizeClass) private var width

  private enum Destination: Hashable {
    case promises
    case mystery(String)
    case prayer(PrayerID)
  }

  private static let prayers: [PrayerID] = [
    .signOfTheCross, .apostlesCreed, .ourFather, .hailMary, .gloryBe, .fatimaPrayer, .hailHolyQueen,
    .closingPrayer, .litanyOfLoreto,
  ]

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 32) {
          let columns = [GridItem(.adaptive(minimum: 320), spacing: 20, alignment: .top)]
          LazyVGrid(columns: columns, spacing: 12) {
            Button {
              app.showsLesson = true
            } label: {
              LinkCard(icon: Image("Rosary"), title: .learnStart, detail: String(localized: .learnStartDetail))
            }
            NavigationLink(value: Destination.promises) {
              LinkCard(
                icon: Image(systemName: "text.book.closed"), title: .learnPromises,
                detail: String(localized: .learnPromisesDetail))
            }
          }
          .buttonStyle(.plain)
          VStack(alignment: .leading, spacing: 12) {
            Text(.learnMysteries).text(.eyebrow)
            LazyVGrid(columns: columns, spacing: 20) {
              ForEach(MysterySet.allCases, id: \.self) { set in
                VStack(alignment: .leading, spacing: 6) {
                  Text(Copy.set(set)).text(.footnote).padding(.horizontal, 4)
                  rows(app.content.mysteries(of: set)) { mystery in
                    NavigationLink(value: Destination.mystery(mystery.id)) { row(mystery) }
                  }
                }
              }
            }
          }
          VStack(alignment: .leading, spacing: 12) {
            Text(.learnPrayers).text(.eyebrow)
            rows(Self.prayers.compactMap { app.book(app.readingLocale).prayer($0) }) { prayer in
              NavigationLink(value: Destination.prayer(PrayerID(rawValue: prayer.id) ?? .hailMary)) {
                HStack {
                  Text(prayer.title).text(.callout).frame(maxWidth: .infinity, alignment: .leading)
                  chevron
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .contentShape(.rect)
              }
            }
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 32)
        .readableWidth(width == .regular ? 1000 : 680)
      }
      .background { Page() }
      .navigationTitle(Text(.learnTitle))
      .navigationDestination(for: Destination.self) { destination in
        switch destination {
        case .promises: PromisesView()
        case let .mystery(id): if let mystery = app.content.mystery(id) { MysteryView(mystery: mystery) }
        case let .prayer(id): PrayerTextView(id: id)
        }
      }
    }
  }

  private var chevron: some View {
    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(theme.faint)
      .accessibilityHidden(true)
  }

  private func rows<Item: Identifiable>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> some View) -> some View {
    VStack(spacing: 0) {
      ForEach(items) { item in
        row(item)
        if item.id != items.last?.id {
          Rectangle().fill(theme.border).frame(height: 1).padding(.leading, 16)
        }
      }
    }
    .buttonStyle(.plain)
    .card()
  }

  private func row(_ mystery: Mystery) -> some View {
    HStack(spacing: 12) {
      if let artwork = theme.artwork(mystery.id) {
        ArtworkThumbnail(artwork: artwork).frame(width: 44, height: 48).clipShape(.rect(cornerRadius: 8))
      }
      Text(mystery.order, format: .number).text(.footnote).foregroundStyle(theme.faint)
      Text(mystery.title(in: app.readingLocale)).text(.callout).frame(maxWidth: .infinity, alignment: .leading)
      chevron
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 52)
    .contentShape(.rect)
  }
}
