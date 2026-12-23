import RosaryKit
import SwiftUI

struct JournalView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  @State private var month: LocalDate?
  @State private var selected: LocalDate?
  @State private var entries: [JournalEntry] = []
  @State private var totals = JournalTotals()
  @State private var removing: JournalEntry?

  private var today: LocalDate { app.today }
  /// The first day of the month on screen.
  private var first: LocalDate { month ?? LocalDate(year: today.year, month: today.month, day: 1) }
  private var length: Int { Calendar(identifier: .gregorian).range(of: .day, in: .month, for: first.noon)?.count ?? 31 }
  private var isCurrentMonth: Bool { first.year == today.year && first.month == today.month }
  private var prayed: Set<LocalDate> { Set(entries.map(\.prayedOn)) }

  private struct Query: Hashable {
    let first: LocalDate
    let revision: Int
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        let isWide = width == .regular
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 40)) : AnyLayout(VStackLayout(spacing: 24))
        VStack(spacing: 24) {
          if app.isJournalUnavailable {
            Label(.journalUnavailable, systemImage: "exclamationmark.triangle").text(.callout)
              .foregroundStyle(theme.rubric).frame(maxWidth: .infinity, alignment: .leading)
          }
          layout {
            calendar.frame(maxWidth: isWide ? 520 : .infinity)
            VStack(spacing: 32) {
              day.frame(maxWidth: .infinity, alignment: .leading)
              if isWide, totals.days > 0 {
                summary
              }
            }
          }
          if !isWide, totals.days > 0 {
            summary
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 32)
        .readableWidth(isWide ? 1000 : 680)
      }
      .background { Page() }
      .navigationTitle(Text(.journalTitle))
      .task(id: Query(first: first, revision: app.journalRevision)) {
        entries = await app.entries(from: first, to: first.adding(days: length - 1))
        totals = await app.totals()
      }
      .confirmationDialog(
        Text(.journalDeleteTitle), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        titleVisibility: .visible, presenting: removing
      ) { entry in
        Button(.journalDelete, role: .destructive) { app.remove(entry) }
      }
    }
  }

  private var calendar: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(first.noon.formatted(.dateTime.month(.wide).year()).capitalizedFirst).text(.headline)
          .accessibilityAddTraits(.isHeader)
        Spacer()
        ControlGroup {
          Button { shift(-1) } label: { Image(systemName: "chevron.backward").frame(width: 44, height: 44) }
            .accessibilityLabel(Text(neighbour(-1).noon, format: .dateTime.month(.wide).year()))
          Button { shift(1) } label: {
            Image(systemName: "chevron.forward").frame(width: 44, height: 44)
              .foregroundStyle(isCurrentMonth ? theme.faint : theme.foreground)
          }
            .accessibilityLabel(Text(neighbour(1).noon, format: .dateTime.month(.wide).year()))
            .disabled(isCurrentMonth)
        }
        .controlGroupStyle(.navigation)
      }
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
        ForEach(today.week, id: \.self) {
          Text($0.noon, format: .dateTime.weekday(.narrow)).text(.caption).accessibilityHidden(true)
        }
        // Counted below zero, so no blank shares its identity with a day.
        ForEach(-((first.weekday + 6) % 7)..<0, id: \.self) { _ in Color.clear.accessibilityHidden(true) }
        ForEach(0..<length, id: \.self) { cell(first.adding(days: $0)) }
      }
      Text(prayed.isEmpty && isCurrentMonth ? .journalEmpty : .journalMonthDays(prayed.count)).text(.footnote)
    }
  }

  private func cell(_ date: LocalDate) -> some View {
    let isPrayed = prayed.contains(date)
    let isSelected = date == (selected ?? today)
    return Button {
      selected = date
    } label: {
      VStack(spacing: 2) {
        Text(date.day, format: .number).text(.callout).monospacedDigit()
          .foregroundStyle(isPrayed ? theme.foreground : theme.muted)
        Circle().fill(isPrayed ? theme.accent : .clear).frame(width: 6, height: 6)
      }
      .frame(maxWidth: .infinity, minHeight: 44)
      .background { if isSelected { Circle().fill(theme.surfaceRaised) } }
      .overlay { if date == today { Circle().stroke(theme.accent) } }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .accessibilityLabel(Text(date.noon, format: .dateTime.weekday(.wide).day().month(.wide)))
    .accessibilityValue(isPrayed ? Text(.journalDecades(entries.filter { $0.prayedOn == date }.reduce(0) { $0 + $1.decades })) : Text(verbatim: ""))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var day: some View {
    let date = selected ?? today
    let prayed = entries.filter { $0.prayedOn == date }
    return VStack(alignment: .leading, spacing: 8) {
      Text(date.noon, format: .dateTime.weekday(.wide).day().month(.wide)).text(.eyebrow)
      if prayed.isEmpty {
        Text(.journalNothing).text(.footnote)
      } else {
        VStack(spacing: 0) { ForEach(prayed) { row($0) } }.card()
      }
    }
  }

  private func row(_ entry: JournalEntry) -> some View {
    HStack(spacing: 12) {
      Image(entry.decades == 5 ? "Rosary" : "Decade").foregroundStyle(theme.accent).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(entry.decades == 5 ? .journalEntryRosary : .journalEntryDecades(entry.decades)).text(.callout)
        Text("\(Copy.set(entry.mysterySet)) · \(Copy.locale(entry.locale))").text(.footnote)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(Duration.seconds(max(60, entry.durationSeconds)), format: .units(allowed: [.hours, .minutes], width: .narrow))
        .text(.footnote).monospacedDigit()
      Menu {
        Button(.journalDelete, systemImage: "trash", role: .destructive) { removing = entry }
      } label: {
        Image(systemName: "ellipsis").foregroundStyle(theme.muted).frame(width: 44, height: 44).contentShape(.rect)
      }
      .accessibilityLabel(Text(.journalDelete))
    }
    .padding(.leading, 16)
    .padding(.trailing, 8)
    .padding(.vertical, 8)
  }

  private var summary: some View {
    let columns = [GridItem(.adaptive(minimum: 100), spacing: 12)]
    return LazyVGrid(columns: columns, spacing: 12) {
      ForEach(
        [
          String(localized: .journalRosaries(totals.rosaries)), String(localized: .journalDecades(totals.decades)),
          String(localized: .journalDays(totals.days)),
        ], id: \.self
      ) {
        Text($0).text(.footnote, theme.foreground).frame(maxWidth: .infinity)
          .padding(.vertical, 12).card()
      }
    }
  }

  private func neighbour(_ delta: Int) -> LocalDate {
    let index = first.year * 12 + first.month - 1 + delta
    return LocalDate(year: index / 12, month: index % 12 + 1, day: 1)
  }

  private func shift(_ delta: Int) {
    withAnimation(reducesMotion ? nil : .snappy) { month = neighbour(delta) }
  }
}
