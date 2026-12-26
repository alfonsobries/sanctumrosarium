import Foundation

/// The colours of a skin in one scheme, as 0xRRGGBB, named by role.
public struct Palette: Hashable, Sendable {
  public let background, surface, surfaceRaised, foreground, muted, faint, border: UInt32
  public let accent, accentForeground, rubric, bead, beadDone: UInt32
}

public struct Skin: Identifiable, Sendable {
  /// PostScript names; a nil `ui` is the system's own face.
  public struct Fonts: Hashable, Sendable {
    public let display, prayer, prayerItalic: String
    public let ui: String?
  }

  public let id: SkinID
  public let fonts: Fonts
  /// Nil keeps the prayer to text alone.
  public let artwork: ArtworkStyle?
  /// A material behind the content.
  public let texture: String?
  /// Every rounded surface in the skin uses this one value.
  public let radius: Double
  /// Illuminated initial on the first word of each prayer.
  public let dropCap: Bool
  /// Every text in the app grows by this factor.
  public let textScale: Double
  public let light: Palette
  public let dark: Palette

  public static subscript(_ id: SkinID) -> Skin { skinTable[id]! }
}

/// The image of a mystery.
public struct Artwork: Hashable, Sendable {
  /// Path inside the folder of mysteries.
  public let file: String
  /// Its dominant colour, shown until it loads.
  public let color: UInt32
  public let title: String
  public let artist: String
  /// Square works fill their frame; any other shape is shown whole.
  public let fillsFrame: Bool

  public static func of(_ mysteryID: String, style: ArtworkStyle) -> Artwork? {
    artworkTable[style]?[mysteryID]
  }
}
