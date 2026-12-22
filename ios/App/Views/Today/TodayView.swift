import RosaryKit
import SwiftUI

struct TodayView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.horizontalSizeClass) private var width
  @State private var choosing: MysterySet?
  @State private var showsSettings = false
  @State private var prayed: [LocalDate: Int] = [:]

  private struct Query: Equatable {
    let day: LocalDate
    let revision: Int
  }

  private var mysteries: [Mystery] { app.content.mysteries(of: app.todaySet) }

  var body: some View {
    @Bindable var app = app
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 32) {
          let isWide = width == .regular
          let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 40)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
          if !isWide {
            heading
          }
          if let prayer = app.prayer {
            resume(prayer)
          }
          layout {
            if let artwork = theme.artwork(mysteries.first?.id) {
              ArtworkFrame(artwork: artwork).frame(maxWidth: 560)
                // The button to pray stays in view without scrolling.
                .containerRelativeFrame(.vertical) { height, _ in isWide ? min(560, height * 0.8) : height * (app.prayer == nil ? 0.34 : 0.22) }
                .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 20) {
              if isWide {
                heading
              }
              list
              actions
            }
          }
          if app.settings.auxilium {
            NavigationLink(value: Destination.auxilium) {
              LinkCard(icon: Image("Cross"), title: .auxiliumTitle, detail: String(localized: .auxiliumToday))
            }
            .buttonStyle(.plain)
          }
          week
          otherSets
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 32)
        .readableWidth(width == .regular ? 1000 : 680)
      }
      .background { Page() }
      .navigationTitle(app.today.noon.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button(.settingsTitle, systemImage: "gearshape") { showsSettings = true }.tint(theme.foreground)
        }
      }
      .navigationDestination(for: Destination.self) { _ in AuxiliumView() }
      .navigationDestination(isPresented: $app.showsAuxilium) { AuxiliumView() }
    }
    .sheet(item: $choosing) { set in Themed { BeginSheet(set: set) } }
    .sheet(isPresented: $showsSettings) { Themed { SettingsView() } }
    // Asked for from outside, the Rosary comes first: nothing may be in its way.
    .onChange(of: app.isPraying) {
      if app.isPraying {
        choosing = nil
        showsSettings = false
      }
    }
    .task(id: Query(day: app.today, revision: app.journalRevision)) {
      let week = app.today.week
      prayed = await app.entries(from: week[0], to: week[6]).reduce(into: [:]) { $0[$1.prayedOn, default: 0] += $1.decades }
    }
  }

  private enum Destination {
    case auxilium
  }

  private var heading: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(.homeToday).text(.eyebrow)
      Text(Copy.set(app.todaySet)).text(.display).accessibilityAddTraits(.isHeader)
    }
    .padding(.top, 12)
  }

  private var list: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(mysteries) { mystery in
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          Text(mystery.order, format: .number).text(.footnote).monospacedDigit().foregroundStyle(theme.faint)
          Text(mystery.title(in: app.readingLocale)).text(.scripture(18))
        }
        .accessibilityElement(children: .combine)
      }
    }
  }

  private var actions: some View {
    VStack(spacing: 8) {
      MainButton(title: .homePray) { Task { await app.begin(app.todaySet) } }
      Button {
        choosing = app.todaySet
      } label: {
        HStack(spacing: 8) {
          Image(systemName: app.settings.mode == .listen ? "speaker.wave.2" : "hand.tap")
          Text(
            "\(String(localized: app.settings.mode == .listen ? .homeSummaryListen : .homeSummaryTap)) · \(Copy.locale(app.settings.prayerLocale))"
          )
          Image(systemName: "chevron.forward").imageScale(.small)
        }
        .text(.footnote)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
    }
  }

  private func resume(_ prayer: PrayerModel) -> some View {
    Button {
      app.isPraying = true
    } label: {
      LinkCard(
        icon: Image("Rosary"), title: .homeResume,
        detail: String(localized: .homeResumeDetail(prayer.step.decade ?? 1, Copy.setShort(prayer.plan.set))))
    }
    .buttonStyle(.plain)
  }

  private var week: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(.homeWeek).text(.eyebrow)
      HStack(spacing: 0) {
        ForEach(app.today.week, id: \.self) { day in
          let decades = prayed[day]
          let isPrayed = decades != nil
          VStack(spacing: 6) {
            Text(day.noon, format: .dateTime.weekday(.narrow)).text(.caption)
              .foregroundStyle(day == app.today ? theme.foreground : theme.muted)
              .fontWeight(day == app.today ? .semibold : nil)
            Circle().fill(isPrayed ? theme.accent : .clear)
              .stroke(isPrayed ? theme.accent : theme.border).frame(width: 10, height: 10)
          }
          .frame(maxWidth: .infinity)
          .accessibilityElement()
          .accessibilityLabel(Text(day.noon, format: .dateTime.weekday(.wide).day()))
          .accessibilityValue(decades.map { Text(.journalDecades($0)) } ?? Text(verbatim: ""))
        }
      }
    }
  }

  private var otherSets: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(.homeOtherSets).text(.eyebrow)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
        ForEach(MysterySet.offered(luminous: app.settings.luminous), id: \.self) { set in
          Button {
            choosing = set
          } label: {
            Text(Copy.setShort(set)).text(.callout)
              .foregroundStyle(set == app.todaySet ? theme.accent : theme.foreground)
              .frame(maxWidth: .infinity, minHeight: 28)
          }
          .buttonStyle(.glass)
          .accessibilityAddTraits(set == app.todaySet ? .isSelected : [])
        }
      }
      Button {
        Task { await app.beginDecade() }
      } label: {
        Text(.homeDecade).text(.headline).foregroundStyle(theme.accent).frame(maxWidth: .infinity, minHeight: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
    }
  }
}

extension MysterySet: @retroactive Identifiable {
  public var id: String { rawValue }
}
