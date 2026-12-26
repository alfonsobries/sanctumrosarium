import RosaryKit
import SwiftUI

struct PrayView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.horizontalSizeClass) private var width
  let prayer: PrayerModel
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  @State private var asksToLeave = false
  @State private var page: Int?

  var body: some View {
    NavigationStack {
      Group {
        if prayer.isFinished {
          FinishedView(decades: prayer.decades) { app.endPrayer() }.transition(.opacity)
        } else {
          pages.toolbar { toolbar }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background { Page() }
      .navigationBarTitleDisplayMode(.inline)
      .animation(.easeOut(duration: 0.3), value: prayer.isFinished)
    }
    .sensoryFeedback(trigger: prayer.position) { _, position in
      let step = prayer.steps[position]
      return step.isAnnouncement || step.prayer == .ourFather ? .impact(weight: .medium) : .selection
    }
    .sensoryFeedback(.success, trigger: prayer.isFinished)
    .onAppear {
      page = prayer.position
      prayer.appear()
      UIApplication.shared.isIdleTimerDisabled = true
    }
    .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    .confirmationDialog(Text(.prayLeaveTitle), isPresented: $asksToLeave, titleVisibility: .visible) {
      Button(.prayLeave, role: .destructive) { app.endPrayer() }
      Button(.prayStay, role: .cancel) {}
    } message: {
      Text(.prayLeaveDetail)
    }
  }

  /// One page per step, side by side: the system's own paging turns them.
  private var pages: some View {
    Pager(count: prayer.steps.count, page: $page) { StepPage(prayer: prayer, index: $0) }
    .onChange(of: page) {
      if let page { prayer.turn(to: page) }
    }
    .onChange(of: prayer.position) { old, new in
      guard page != new else {
        return
      }
      // A jump to another part goes straight there; turning dozens of pages would only distract.
      withAnimation(abs(new - old) == 1 && !reducesMotion ? .smooth(duration: 0.3) : nil) { page = new }
    }
    .safeAreaBar(edge: .bottom) { ControlDock(prayer: prayer) }
    .accessibilityAction(.magicTap) { prayer.advance() }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) {
      Button(.prayClose, systemImage: "xmark") {
        if prayer.hasBarelyBegun {
          app.endPrayer()
        } else {
          asksToLeave = true
        }
      }
      .tint(theme.foreground)
    }
    ToolbarItem(placement: .principal) {
      // Two lines at most: the page itself says which set the mystery belongs to.
      VStack(spacing: 0) {
        Text(title).text(.footnote, theme.foreground).fontWeight(.semibold).lineLimit(2).minimumScaleFactor(0.7)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        if prayer.mysteryID(of: prayer.step) == nil {
          Text(Copy.set(prayer.plan.set)).text(.footnote).lineLimit(1)
        }
      }
      // The bar offers one line unless it is told the width to wrap at.
      .frame(idealWidth: width == .regular ? 400 : 184, maxWidth: width == .regular ? 400 : 184)
      .dynamicTypeSize(...DynamicTypeSize.xLarge)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
    }
    ToolbarItemGroup(placement: .topBarTrailing) {
      Menu(.prayGoTo, systemImage: "list.bullet") {
        Picker(.prayGoTo, selection: Binding(get: { currentSection }, set: { prayer.go(to: $0) })) {
          ForEach(prayer.sections, id: \.start) { Text(label($0)).tag($0.start) }
        }
      }
      .tint(theme.foreground)
      DisplayMenu(isListening: prayer.isListening).tint(theme.foreground)
    }
  }

  private var currentSection: Int {
    prayer.sections.last { $0.start <= prayer.position }?.start ?? 0
  }

  private var title: String {
    if let id = prayer.mysteryID(of: prayer.step) {
      return app.content.mystery(id)?.title(in: prayer.plan.locale) ?? ""
    }
    return String(localized: prayer.step.section == .closing ? .prayClosing : .prayOpening)
  }

  private func label(_ section: SequenceSection) -> String {
    switch section.kind {
    case .opening: String(localized: .prayOpening)
    case let .decade(number, id): "\(number). \(app.content.mystery(id)?.title(in: prayer.plan.locale) ?? "")"
    case .pope: String(localized: .prayForThePope)
    case let .closing(id): app.book(app.readingLocale).prayer(id)?.title ?? ""
    }
  }
}

private struct DisplayMenu: View {
  @Environment(AppModel.self) private var app
  let isListening: Bool

  var body: some View {
    @Bindable var app = app
    Menu(.displayTitle, systemImage: "textformat.size") {
      Picker(selection: $app.settings.mode) {
        Text(.optionsListen).tag(Settings.Mode.listen)
        Text(.optionsTap).tag(Settings.Mode.tap)
      } label: {
        Label(.optionsMode, systemImage: "speaker.wave.2")
      }
      if isListening {
        Picker(selection: $app.settings.rate) {
          ForEach(Settings.rates, id: \.self) { Text(Copy.rate($0)).tag($0) }
        } label: {
          Label(.settingsRate, systemImage: "gauge.with.dots.needle.50percent")
        }
      }
      Picker(selection: $app.settings.appearance) {
        ForEach(Settings.Appearance.allCases, id: \.self) { Text(Copy.theme($0)).tag($0) }
      } label: {
        Label(.settingsTheme, systemImage: "circle.lefthalf.filled")
      }
      Picker(selection: $app.settings.textSize) {
        ForEach(Settings.TextSize.allCases, id: \.self) { Text(Copy.textSize($0)).tag($0) }
      } label: {
        Label(.settingsTextSize, systemImage: "textformat.size")
      }
    }
    .pickerStyle(.menu)
  }
}

private struct FinishedView: View {
  @Environment(\.theme) private var theme
  let decades: Int
  let onDone: () -> Void

  var body: some View {
    VStack(spacing: 24) {
      LatinCross().stroke(theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round)).frame(width: 30, height: 46)
        .accessibilityHidden(true)
      VStack(spacing: 8) {
        Text(.prayDoneTitle).text(.title).accessibilityAddTraits(.isHeader)
        Text(.prayDoneDecades(decades)).text(.callout).foregroundStyle(theme.muted)
      }
      .multilineTextAlignment(.center)
      MainButton(title: .prayDone, action: onDone)
    }
    .readableWidth(420)
    .padding(32)
  }
}
