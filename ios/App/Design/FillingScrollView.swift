import SwiftUI

/// Content that fills the screen when it fits, and scrolls when the text is too large for it.
struct FillingScrollView<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        content.frame(minHeight: proxy.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }
}
