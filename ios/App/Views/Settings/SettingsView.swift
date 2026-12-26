import RosaryKit
import SwiftUI

struct SettingsView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.theme) private var theme

  private enum Destination: Hashable {
    case voice, rosary, reminder, auxilium, appearance
  }

  var body: some View {
    @Bindable var app = app
    NavigationStack {
      SettingsForm(title: .settingsTitle) {
        Section(.settingsPrayer) {
          Picker(selection: $app.settings.prayerLocale) {
            ForEach(PrayerLocale.allCases, id: \.self) { Text(Copy.locale($0)).tag($0) }
          } label: {
            Label(.settingsLanguage, systemImage: "character.book.closed")
          }
          row(
            .voice, .settingsVoice, "waveform",
            value: app.settings.mode == .listen
              ? "\(String(localized: .optionsListen)) · \(Copy.rate(app.settings.rate))" : String(localized: .optionsTap))
          NavigationLink(value: Destination.rosary) {
            Label {
              Text(.settingsRosaryOptions)
              Text(.settingsRosaryOptionsDetail)
            } icon: {
              Image("Rosary")
            }
          }
        }
        Section(.remindersTitle) {
          row(
            .reminder, .settingsReminder, "bell",
            value: app.settings.rosaryReminder
              ? ReminderTime.date(app.settings.rosaryReminderAt).formatted(date: .omitted, time: .shortened)
              : String(localized: .settingsOff))
        }
        Section(.settingsDevotions) {
          row(
            .auxilium, .auxiliumTitle, "shield",
            value: String(localized: app.settings.auxilium ? .settingsOn : .settingsOff))
        }
        Section(.settingsAppearance) {
          row(.appearance, .settingsSkin, "paintpalette", value: Copy.skin(app.settings.skin))
        }
        AboutSection()
      }
      .navigationDestination(for: Destination.self) { destination in
        switch destination {
        case .voice: VoiceSettings()
        case .rosary: RosarySettings()
        case .reminder: ReminderSettings()
        case .auxilium: AuxiliumSettings()
        case .appearance: AppearanceSettings()
        }
      }
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }.tint(theme.foreground)
        }
      }
    }
  }

  private func row(_ destination: Destination, _ title: LocalizedStringResource, _ icon: String, value: String) -> some View {
    NavigationLink(value: destination) {
      LabeledContent {
        Text(value)
      } label: {
        Label(title, systemImage: icon)
      }
    }
  }
}

/// A page of settings on the skin's colours.
struct SettingsForm<Content: View>: View {
  @Environment(\.theme) private var theme
  let title: LocalizedStringResource
  @ViewBuilder let content: Content

  var body: some View {
    Form { Group { content }.listRowBackground(theme.surface) }
      .scrollContentBackground(.hidden)
      .background(theme.background)
      .navigationTitle(Text(title))
      .navigationBarTitleDisplayMode(.inline)
  }
}

private struct VoiceSettings: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    @Bindable var app = app
    SettingsForm(title: .settingsVoice) {
      Section {
        Picker(.settingsMode, selection: $app.settings.mode) {
          Text(.optionsListen).tag(Settings.Mode.listen)
          Text(.optionsTap).tag(Settings.Mode.tap)
        }
      }
      Section {
        Picker(.settingsPause, selection: $app.settings.pauseSeconds) {
          Text(.settingsNone).tag(0)
          ForEach([1, 3, 5, 10], id: \.self) { Text(.settingsSeconds($0)).tag($0) }
        }
        .pickerStyle(.inline)
      }
      Section {
        Picker(.settingsRate, selection: $app.settings.rate) {
          ForEach(Settings.rates, id: \.self) { Text(Copy.rate($0)).tag($0) }
        }
        .pickerStyle(.inline)
      }
    }
  }
}

private struct RosarySettings: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    @Bindable var app = app
    SettingsForm(title: .settingsRosaryOptions) {
      Section {
        SettingToggle(.optionsReading, detail: .optionsReadingDetail, isOn: $app.settings.reading)
        Picker(.settingsGospel, selection: $app.settings.gospel) {
          Text(.settingsGospelRotate).tag(ReadingPreference.rotate)
          ForEach(Evangelist.allCases, id: \.self) {
            Text(.settingsGospelFixed(Copy.evangelist($0))).tag(ReadingPreference.fixed($0))
          }
        }
        .disabled(!app.settings.reading)
      } header: {
        Text(.settingsReadings)
      } footer: {
        Text(.settingsGospelHint)
      }
      Section(.settingsCalendar) {
        SettingToggle(
          .settingsLuminous, detail: app.settings.luminous ? .settingsLuminousOn : .settingsLuminousOff,
          isOn: $app.settings.luminous)
      }
      OpeningFormSection()
      Section(.settingsOptional) {
        SettingToggle(.settingsFatima, isOn: $app.settings.fatimaPrayer)
        SettingToggle(.settingsPope, isOn: $app.settings.prayerForThePope)
        SettingToggle(.settingsLitany, isOn: $app.settings.litany)
      }
      Section(.settingsLearning) {
        SettingToggle(.optionsGuided, detail: .optionsGuidedDetail, isOn: $app.settings.guided)
      }
    }
  }
}

enum ReminderTime {
  static func date(_ minutes: Int) -> Date {
    Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
  }

  static func minutes(_ date: Date) -> Int {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
  }
}

/// A daily reminder's switch and time. Turning it on is when the system asks for permission.
private struct ReminderControls: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Binding var isOn: Bool
  @Binding var minutes: Int

  var body: some View {
    SettingToggle(.remindersDaily, isOn: $isOn)
      .onChange(of: isOn) {
        if isOn {
          Task { await app.reminders.askPermission(then: app.settings) }
        }
      }
    if isOn {
      DatePicker(
        .remindersTime,
        selection: Binding(get: { ReminderTime.date(minutes) }, set: { minutes = ReminderTime.minutes($0) }),
        displayedComponents: .hourAndMinute)
      if app.reminders.isDenied {
        VStack(alignment: .leading, spacing: 8) {
          Text(.remindersDenied).foregroundStyle(theme.rubric)
          if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            Link(destination: url) { Text(.remindersOpenSettings) }
          }
        }
      }
    }
  }
}

private struct ReminderSettings: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    @Bindable var app = app
    SettingsForm(title: .settingsReminder) {
      Section {
        ReminderControls(isOn: $app.settings.rosaryReminder, minutes: $app.settings.rosaryReminderAt)
      } footer: {
        Text(.remindersHint)
      }
    }
  }
}

private struct AuxiliumSettings: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    @Bindable var app = app
    SettingsForm(title: .auxiliumTitle) {
      Section {
        Text(.auxiliumWhat)
        Text(.auxiliumMembership)
      } footer: {
        Text(.auxiliumApproval)
      }
      Section {
        SettingToggle(.auxiliumEnable, detail: .auxiliumEnableDetail, isOn: $app.settings.auxilium)
        if app.settings.auxilium {
          ReminderControls(isOn: $app.settings.auxiliumReminder, minutes: $app.settings.auxiliumReminderAt)
        }
      }
      if let auxilium = try? app.content.auxilium(in: app.settings.prayerLocale) {
        Section(.auxiliumLinks) {
          Link(destination: auxilium.links.home) { Text(.auxiliumSite) }
          Link(destination: auxilium.links.requirements) { Text(.auxiliumRequirements) }
          Link(destination: auxilium.links.faq) { Text(.auxiliumFaq) }
          Link(destination: auxilium.source.url) { Text(.auxiliumBooklet) }
        }
        Section(.auxiliumSources) {
          ForEach(auxilium.sources, id: \.self) { source in
            Link(destination: source.url) {
              VStack(alignment: .leading) {
                Text(source.publisher)
                Text(source.title).font(.footnote).foregroundStyle(.secondary)
              }
            }
          }
        }
      }
    }
  }
}

private struct AppearanceSettings: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme

  var body: some View {
    @Bindable var app = app
    SettingsForm(title: .settingsAppearance) {
      Section(.settingsSkin) {
        ScrollView(.horizontal) {
          HStack(spacing: 12) {
            ForEach(SkinID.allCases, id: \.self) { id in
              SkinPreview(id: id, isSelected: app.settings.skin == id) { app.settings.skin = id }
            }
          }
          .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
      }
      .listRowBackground(Color.clear)
      Section {
        Picker(.settingsTheme, selection: $app.settings.appearance) {
          ForEach(Settings.Appearance.allCases, id: \.self) { Text(Copy.theme($0)).tag($0) }
        }
        Picker(.settingsTextSize, selection: $app.settings.textSize) {
          ForEach(Settings.TextSize.allCases, id: \.self) { Text(Copy.textSize($0)).tag($0) }
        }
      }
    }
    .sensoryFeedback(.selection, trigger: app.settings.skin)
  }
}

/// A small page of the prayer drawn in a skin, so each style is chosen by sight.
private struct SkinPreview: View {
  @Environment(\.theme) private var current
  let id: SkinID
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    let theme = Theme(skin: Skin[id], isDark: current.isDark)
    let shape = RoundedRectangle(cornerRadius: min(theme.skin.radius, 20) + 4, style: .continuous)
    Button(action: action) {
      VStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 8) {
          Text(Copy.set(.joyful)).font(.custom(theme.skin.fonts.display, fixedSize: 17)).lineLimit(2)
          if let artwork = theme.artwork("joyful-1-annunciation") {
            ArtworkThumbnail(artwork: artwork).clipShape(.rect(cornerRadius: min(theme.skin.radius, 14)))
          } else {
            Text(verbatim: "Ave Maria, gratia plena, Dominus tecum.")
              .font(.custom(theme.skin.fonts.prayer, fixedSize: 14)).frame(maxHeight: .infinity, alignment: .top)
          }
          HStack(spacing: 4) {
            ForEach(0..<5) { Circle().fill($0 < 2 ? theme.beadDone : theme.bead).frame(width: 8, height: 8) }
            Spacer()
            Circle().fill(theme.accent).frame(width: 20, height: 20)
          }
        }
        .foregroundStyle(theme.foreground)
        .padding(12)
        .frame(width: 132, height: 220)
        .background { Page().environment(\.theme, theme) }
        .clipShape(shape)
        .overlay { shape.strokeBorder(isSelected ? theme.accent : theme.border, lineWidth: isSelected ? 2 : 1) }
        Text(Copy.skin(id)).text(.footnote).fontWeight(isSelected ? .semibold : nil)
          .foregroundStyle(isSelected ? current.foreground : current.muted)
      }
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Copy.skin(id))
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }
}

/// The website's pages and the app's version, at the foot of the settings.
private struct AboutSection: View {
  private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

  private func page(_ english: String, _ spanish: String) -> URL {
    URL(string: "https://sanctumrosarium.app/\(AppModel.interfaceLanguage == "en" ? english : "es/\(spanish)")")!
  }

  var body: some View {
    Section {
      Link(destination: page("", "")) { Label(.settingsAboutWebsite, systemImage: "globe") }
      Link(destination: page("help/", "ayudar/")) { Label(.settingsAboutHelp, systemImage: "hands.and.sparkles") }
      Link(destination: page("support/", "soporte/")) { Label(.settingsAboutSupport, systemImage: "lifepreserver") }
      Link(destination: page("privacy/", "privacidad/")) { Label(.settingsAboutPrivacy, systemImage: "hand.raised") }
      Link(destination: page("terms/", "terminos/")) { Label(.settingsAboutTerms, systemImage: "doc.text") }
    } header: {
      Text(.settingsAbout)
    } footer: {
      Text(.settingsAboutVersion(version)).frame(maxWidth: .infinity)
    }
  }
}
