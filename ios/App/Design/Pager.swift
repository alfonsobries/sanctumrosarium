import SwiftUI

/// Pages side by side, each as wide as the screen. Where the system keeps its bars at one
/// side, a page still reaches the edge and only its content stays clear of them, so the
/// next one never shows underneath. What scrolls behind the bottom bar fades out.
struct Pager<Content: View>: View {
  let count: Int
  @Binding var page: Int?
  @ViewBuilder let content: (Int) -> Content

  var body: some View {
    GeometryReader { proxy in
      let insets = proxy.safeAreaInsets
      ScrollView(.horizontal) {
        LazyHStack(spacing: 0) {
          ForEach(0..<count, id: \.self) { index in
            content(index)
              .safeAreaPadding(.leading, insets.leading)
              .safeAreaPadding(.trailing, insets.trailing)
              .containerRelativeFrame(.horizontal)
          }
        }
        .scrollTargetLayout()
      }
      .scrollTargetBehavior(.paging)
      .scrollEdgeEffectHidden(true)
      .scrollPosition(id: $page)
      .scrollIndicators(.hidden)
      .ignoresSafeArea(.container, edges: .horizontal)
      .mask {
        VStack(spacing: 0) {
          Color.black
          LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 36)
          Color.clear.frame(height: max(0, insets.bottom - 24))
        }
        .ignoresSafeArea()
      }
    }
  }
}
