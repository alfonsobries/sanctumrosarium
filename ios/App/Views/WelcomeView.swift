import RosaryKit
import SwiftUI

struct WelcomeView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme

  private var deviceLocale: PrayerLocale {
    let locale = Locale.current
    if AppModel.interfaceLanguage == "en" {
      return .english
    }
    return locale.region?.identifier == "ES" ? .spain : .mexico
  }

  var body: some View {
    @Bindable var app = app
    ScrollView {
      VStack(spacing: 40) {
        VStack(spacing: 20) {
          Image("Brand").renderingMode(.template).resizable().frame(width: 112, height: 112)
            .foregroundStyle(theme.accent).accessibilityHidden(true)
          VStack(spacing: 8) {
            Text(.onboardingTitle).text(.display).accessibilityAddTraits(.isHeader)
            Text(.onboardingSubtitle).text(.callout).foregroundStyle(theme.muted)
          }
          .multilineTextAlignment(.center)
        }
        .frame(maxHeight: .infinity)
        VStack(spacing: 32) {
          VStack(spacing: 8) {
            Text(.onboardingLanguage).text(.eyebrow)
            Picker(.onboardingLanguage, selection: $app.settings.prayerLocale) {
              ForEach([deviceLocale == .spain ? .spain : .mexico, PrayerLocale.english, .latin], id: \.self) {
                Text(Copy.ownName($0)).tag($0)
              }
            }
            .pickerStyle(.segmented)
          }
          GlassEffectContainer {
            VStack(spacing: 12) {
              MainButton(title: .onboardingKnow) {
                app.settings.guided = false
                app.settings.onboarded = true
              }
              MainButton(title: .onboardingLearn, isProminent: false) {
                app.settings.guided = true
                app.settings.onboarded = true
                app.showsLesson = true
              }
            }
          }
        }
      }
      .readableWidth(480)
      .padding(24)
      .containerRelativeFrame(.vertical) { height, _ in height }
    }
    .scrollBounceBehavior(.basedOnSize)
    .background { Page() }
    .onAppear { app.settings.prayerLocale = deviceLocale }
  }
}
