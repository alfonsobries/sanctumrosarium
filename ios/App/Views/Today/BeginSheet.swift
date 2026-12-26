import RosaryKit
import SwiftUI

/// The choices that matter right before praying.
struct BeginSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.theme) private var theme
  @State var set: MysterySet

  var body: some View {
    @Bindable var app = app
    NavigationStack {
      Form {
        Section {
          Picker(.optionsMysteries, selection: $set) {
            ForEach(MysterySet.offered(luminous: app.settings.luminous), id: \.self) { Text(Copy.set($0)).tag($0) }
          }
          Picker(.optionsMode, selection: $app.settings.mode) {
            Text(.optionsListen).tag(Settings.Mode.listen)
            Text(.optionsTap).tag(Settings.Mode.tap)
          }
          Picker(.optionsLanguage, selection: $app.settings.prayerLocale) {
            ForEach(PrayerLocale.allCases, id: \.self) { Text(Copy.locale($0)).tag($0) }
          }
          Picker(.settingsTheme, selection: $app.settings.appearance) {
            ForEach(Settings.Appearance.allCases, id: \.self) { Text(Copy.theme($0)).tag($0) }
          }
        }
        .listRowBackground(theme.surface)
        OpeningFormSection().listRowBackground(theme.surface)
        Section {
          SettingToggle(.optionsGuided, detail: .optionsGuidedDetail, isOn: $app.settings.guided)
          SettingToggle(.optionsReading, detail: .optionsReadingDetail, isOn: $app.settings.reading)
        }
        .listRowBackground(theme.surface)
      }
      .scrollContentBackground(.hidden)
      .background(theme.background)
      .navigationTitle(Text(.optionsTitle))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }.tint(theme.foreground)
        }
      }
      .safeAreaBar(edge: .bottom) {
        MainButton(title: .optionsStart) {
          dismiss()
          Task { await app.begin(set) }
        }
        .readableWidth(480)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
      }
    }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
  }
}

/// How the first three Hail Marys are said, where the language has more than one form.
struct OpeningFormSection: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    @Bindable var app = app
    let book = app.book(app.settings.prayerLocale)
    let form = book.openingForm(app.settings.openingForm)
    if book.openingForms.count > 1 {
      Section {
        Picker(.settingsOpeningForm, selection: Binding(get: { form }, set: { app.settings.openingForm = $0 })) {
          ForEach(book.openingForms, id: \.self) { Text(Copy.openingForm($0)).tag($0) }
        }
        .pickerStyle(.navigationLink)
      } footer: {
        Text(Copy.openingFormHint(form))
      }
    }
  }
}

struct SettingToggle: View {
  @Environment(\.theme) private var theme
  let title: LocalizedStringResource
  let detail: LocalizedStringResource?
  @Binding var isOn: Bool

  init(_ title: LocalizedStringResource, detail: LocalizedStringResource? = nil, isOn: Binding<Bool>) {
    self.title = title
    self.detail = detail
    _isOn = isOn
  }

  var body: some View {
    Toggle(isOn: $isOn) {
      Text(title)
      if let detail {
        Text(detail)
      }
    }
    .tint(theme.accent)
  }
}
