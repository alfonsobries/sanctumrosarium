import RosaryKit
import SwiftUI

/// The beads of the current decade, or of the opening, strung in a line.
struct BeadRow: View {
  @Environment(\.theme) private var theme
  let state: BeadState
  var scale: CGFloat = 1

  private enum Shape {
    case cross, large, small
  }

  private struct Place: Identifiable {
    let id: Int
    let shape: Shape
    let isDone: Bool
    let isCurrent: Bool
    let x: CGFloat
  }

  private var places: [Place] {
    var x: CGFloat = 6
    var previous: Shape?
    func place(_ id: Int, _ shape: Shape, done: Bool, current: Bool) -> Place {
      // The Our Father bead stands a little apart from the Hail Marys, as on the cord.
      if let last = previous {
        x += last != .small || shape != .small ? 15 : 11
      }
      previous = shape
      return Place(id: id, shape: shape, isDone: done, isCurrent: current, x: x)
    }
    switch state {
    case let .opening(prayed, current):
      return (0..<5).map {
        place(
          $0, $0 == 0 ? .cross : $0 == 1 ? .large : .small, done: $0 == 0 ? current != 0 : $0 <= prayed,
          current: current == $0)
      }
    case let .decade(ourFather, prayed, current):
      return (0...10).map {
        place(
          $0, $0 == 0 ? .large : .small, done: $0 == 0 ? ourFather == .done : $0 <= prayed,
          current: $0 == 0 ? ourFather == .current : current == $0)
      }
    }
  }

  var body: some View {
    let places = places
    let width = (places.last?.x ?? 0) + 6
    ZStack(alignment: .topLeading) {
      Rectangle().fill(theme.faint.opacity(0.55)).frame(width: width - 12, height: 1).position(x: width / 2, y: 11)
      ForEach(places) { place in
        bead(place).position(x: place.x, y: 11)
      }
    }
    .frame(width: width, height: 22)
    .scaleEffect(scale)
    .frame(width: width * scale, height: 22 * scale)
    .animation(.snappy(duration: 0.25), value: state)
    .accessibilityHidden(true)
  }

  @ViewBuilder private func bead(_ place: Place) -> some View {
    let color = place.isCurrent ? theme.accent : place.isDone ? theme.beadDone : theme.bead
    switch place.shape {
    case .cross:
      LatinCross()
        .stroke(
          place.isCurrent || place.isDone ? color : theme.muted, style: StrokeStyle(lineWidth: 1.75, lineCap: .round)
        )
        .frame(width: 7.7, height: 12)
    case .large, .small:
      let radius: CGFloat = (place.shape == .large ? 4.5 : 3) + (place.isCurrent ? 1 : 0)
      Circle().fill(color).frame(width: radius * 2, height: radius * 2)
        .background { Circle().fill(theme.accent.opacity(place.isCurrent ? 0.35 : 0)).padding(-2.5) }
    }
  }
}

nonisolated struct LatinCross: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.midX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
    path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.3))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.3))
    return path
  }
}
