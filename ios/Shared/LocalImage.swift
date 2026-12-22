import ImageIO
import RosaryKit
import SwiftUI

/// Images decoded off the main thread at the size they are shown, kept while there is room.
actor ImageStore {
  static let shared = ImageStore()
  private let cache = NSCache<NSString, UIImage>()

  func image(_ url: URL, pixels: Int) -> UIImage? {
    let key = "\(pixels) \(url.path)" as NSString
    if let known = cache.object(forKey: key) {
      return known
    }
    guard let image = Self.decode(url, pixels: pixels) else {
      return nil
    }
    cache.setObject(image, forKey: key)
    return image
  }

  nonisolated static func decode(_ url: URL, pixels: Int) -> UIImage? {
    let options =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
      ] as [CFString: Any] as CFDictionary
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    else {
      return nil
    }
    return UIImage(cgImage: decoded)
  }
}

/// An image shipped with the app. It takes the room it is offered and fades in when ready.
struct LocalImage: View {
  let url: URL
  var contentMode = ContentMode.fill
  @State private var image: UIImage?
  @Environment(\.displayScale) private var scale

  var body: some View {
    GeometryReader { proxy in
      Color.clear
        .overlay {
          if let image {
            Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode).transition(.opacity)
          }
        }
        .clipped()
        .task(id: Request(url: url, pixels: Int(max(proxy.size.width, proxy.size.height) * scale))) {
          let pixels = Int(max(proxy.size.width, proxy.size.height) * scale)
          guard pixels > 0 else {
            return
          }
          // A work shown filling a frame needs more than the frame's longest side.
          let loaded = await ImageStore.shared.image(url, pixels: contentMode == .fill ? pixels * 3 / 2 : pixels)
          withAnimation(image == nil ? .easeOut(duration: 0.2) : nil) { image = loaded }
        }
    }
  }

  private struct Request: Hashable {
    let url: URL
    let pixels: Int
  }
}

/// A square frame for a mystery's image. Square works fill it edge to edge; a work of any
/// other shape is shown whole, never cropped, over a soft blur of the same picture.
struct ArtworkFrame: View {
  @Environment(\.theme) private var theme
  let artwork: Artwork

  var body: some View {
    Color(artwork.color)
      .aspectRatio(1, contentMode: .fit)
      .overlay {
        if !artwork.fillsFrame {
          LocalImage(url: Media.mystery(artwork)).blur(radius: 24).opacity(0.85).padding(-20)
        }
      }
      .overlay { LocalImage(url: Media.mystery(artwork), contentMode: artwork.fillsFrame ? .fill : .fit) }
      .clipShape(theme.card)
      .accessibilityElement()
      .accessibilityLabel("\(artwork.title), \(artwork.artist)")
      .accessibilityAddTraits(.isImage)
  }
}

struct ArtworkThumbnail: View {
  let artwork: Artwork

  var body: some View {
    Color(artwork.color).overlay { LocalImage(url: Media.mystery(artwork)) }.clipped().accessibilityHidden(true)
  }
}
