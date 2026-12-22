import RosaryKit
import SwiftUI

/// How to pray the Rosary, one idea per page.
struct LessonView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.theme) private var theme
  @Environment(\.dismiss) private var dismiss
  @State private var page: Int? = 0

  var body: some View {
    NavigationStack {
      if let lesson = try? app.content.learn(language: AppModel.interfaceLanguage).howToPray {
        let index = page ?? 0
        let isLast = index == lesson.pages.count - 1
        ScrollView(.horizontal) {
          LazyHStack(spacing: 0) {
            ForEach(lesson.pages.indices, id: \.self) { index in
              pageView(lesson, index).containerRelativeFrame(.horizontal)
            }
          }
          .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollEdgeEffectHidden(true, for: .top)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .safeAreaBar(edge: .bottom) {
          VStack(spacing: 4) {
            MainButton(title: isLast ? .learnPrayNow : .learnNext) {
              if isLast {
                app.settings.guided = true
                dismiss()
                Task { await app.begin(app.todaySet) }
              } else {
                withAnimation(.smooth) { page = index + 1 }
              }
            }
            if isLast {
              Button { dismiss() } label: {
                Text(.learnFinish).text(.headline).foregroundStyle(theme.accent).frame(minHeight: 44)
              }
            }
          }
          .readableWidth(480)
          .padding(.horizontal, 24)
          .padding(.bottom, 8)
        }
        .background { Page() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { dismiss() }.tint(theme.foreground)
          }
          ToolbarItem(placement: .principal) {
            HStack(spacing: 6) {
              ForEach(lesson.pages.indices, id: \.self) {
                Capsule().fill($0 <= index ? theme.accent : theme.bead).frame(width: 26, height: 3)
              }
            }
            .accessibilityElement()
            .accessibilityLabel(Text(.learnLessonOf(index + 1, lesson.pages.count)))
          }
        }
      }
    }
  }

  private func pageView(_ lesson: Lesson, _ index: Int) -> some View {
    let page = lesson.pages[index]
    return ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        VStack(alignment: .leading, spacing: 12) {
          Text(lesson.title).text(.eyebrow)
          Text(page.title).text(.display).accessibilityAddTraits(.isHeader)
        }
        if let figure = page.figure {
          self.figure(figure).frame(maxWidth: .infinity)
        }
        Text(page.body).text(.body)
        if let quote = page.quote {
          VStack(alignment: .leading, spacing: 8) {
            Text(quote.text).text(.scripture(19, italic: true)).textSelection(.enabled)
            Text(quote.cite).text(.footnote)
          }
          .padding(.leading, 16)
          .overlay(alignment: .leading) { theme.accent.frame(width: 2) }
        }
        if index == lesson.pages.count - 1 {
          Link(destination: lesson.source.url) {
            Text("\(String(localized: .learnSource)): \(lesson.source.title)").text(.caption)
              .multilineTextAlignment(.leading)
          }
        }
      }
      .readableWidth()
      .padding(24)
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  @ViewBuilder private func figure(_ figure: Lesson.Figure) -> some View {
    switch figure {
    case .cross:
      LatinCross().stroke(theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round)).frame(width: 48, height: 74)
        .accessibilityHidden(true)
    case .opening: BeadRow(state: .opening(prayed: 4, current: nil), scale: 2.4)
    case .decade: BeadRow(state: .decade(ourFather: .done, prayed: 10, current: nil), scale: 2)
    case .sets:
      VStack(spacing: 8) {
        ForEach(MysterySet.allCases, id: \.self) { set in
          HStack(spacing: 12) {
            Circle().fill(theme.accent).frame(width: 8, height: 8)
            Text(Copy.set(set)).text(.callout)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .card()
        }
      }
    }
  }
}
