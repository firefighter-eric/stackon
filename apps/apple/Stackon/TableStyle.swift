import ImageIO
import SwiftUI

enum TableTheme {
  static let ivory = Color(red: 1, green: 0.93, blue: 0.76)
  static let gold = Color(red: 1, green: 0.82, blue: 0.44)
  static let brass = Color(red: 0.80, green: 0.56, blue: 0.24)
  static let bronze = Color(red: 0.28, green: 0.12, blue: 0.025)

  static let rim = LinearGradient(
    colors: [ivory, brass, bronze, gold, bronze],
    startPoint: .top, endPoint: .bottom)
  static let selected = LinearGradient(
    colors: [brass, ivory, gold, Color(red: 0.82, green: 0.53, blue: 0.11), gold],
    startPoint: .top, endPoint: .bottom)

  static func font(_ size: CGFloat) -> Font {
    .custom("STSongti-SC-Bold", fixedSize: size)
  }
}

struct TableArt: View {
  let name: String
  let tiled: Bool

  init(_ name: String, tiled: Bool = false) {
    self.name = name
    self.tiled = tiled
  }

  // The web and Apple apps package the same lossily compressed sprites.
  // Decode once outside the per-gesture rendering path.
  private static var cache = [String: CGImage]()

  private static func artwork(_ name: String) -> CGImage? {
    if let cached = cache[name] { return cached }
    guard let url = Bundle.main.url(forResource: name, withExtension: "webp", subdirectory: "art"),
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    cache[name] = image
    return image
  }

  var body: some View {
    if let bitmap = Self.artwork(name) {
      Image(decorative: bitmap, scale: tiled ? 2 : 1)
        .resizable(resizingMode: tiled ? .tile : .stretch)
        .interpolation(.high)
        .allowsHitTesting(false)
    } else {
      Color.clear
        .onAppear { assertionFailure("Missing artwork: \(name).webp") }
    }
  }
}

struct PlayingCard: View {
  let value: Int
  var width: CGFloat = 40

  var body: some View {
    let suit = value / 13
    let glyph = ["♠", "♥", "♦", "♣"][suit]
    let rank = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"][value % 13]
    let paper = RoundedRectangle(cornerRadius: width * 0.105, style: .continuous)
    VStack(spacing: 0) {
      Text(verbatim: rank).font(.custom("Georgia-Bold", fixedSize: width * 0.50))
      Text(verbatim: glyph).font(.custom("Georgia", fixedSize: width * 0.55))
    }
    .lineLimit(1)
    .minimumScaleFactor(0.65)
    .foregroundStyle(suit == 1 || suit == 2 ? Color(red: 0.71, green: 0.11, blue: 0.09) : .black)
    .frame(width: width, height: width * 1.4)
    .background(
      LinearGradient(
        colors: [.white, Color(red: 1, green: 0.96, blue: 0.87)],
        startPoint: .topLeading, endPoint: .bottomTrailing),
      in: paper
    )
    .overlay { paper.stroke(.white.opacity(0.7), lineWidth: 1) }
    .shadow(color: .black.opacity(0.55), radius: 2, y: 2)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(["黑桃", "红心", "方块", "梅花"][suit] + rank)
  }
}

struct EnamelButtonStyle: ButtonStyle {
  enum Tint {
    case amber, green, red, leather

    var base: Color {
      switch self {
      case .amber: Color(red: 0.77, green: 0.40, blue: 0.02)
      case .green: Color(red: 0.10, green: 0.34, blue: 0.16)
      case .red: Color(red: 0.55, green: 0.10, blue: 0.08)
      case .leather: TableTheme.bronze
      }
    }
  }

  let tint: Tint
  let height: CGFloat
  @Environment(\.isEnabled) private var enabled

  init(_ tint: Tint, height: CGFloat = 46) {
    self.tint = tint
    self.height = height
  }

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(TableTheme.font(max(14, height * 0.38)))
      .foregroundStyle(TableTheme.ivory)
      .lineLimit(1)
      .minimumScaleFactor(0.62)
      .shadow(color: .black.opacity(0.77), radius: 1, y: 1)
      .padding(.horizontal, 6)
      .frame(maxWidth: .infinity)
      .frame(height: height)
      .background {
        Capsule().fill(tint.base)
          .overlay {
            if tint == .leather {
              TableArt("hide").clipShape(Capsule())
            }
          }
          .overlay {
            Capsule().fill(
              LinearGradient(
                stops: [
                  .init(color: .white.opacity(0.60), location: 0),
                  .init(color: .white.opacity(0.09), location: 0.40),
                  .init(color: .black.opacity(0.07), location: 0.48),
                  .init(color: .black.opacity(0.32), location: 0.85),
                  .init(color: .white.opacity(0.10), location: 1),
                ], startPoint: .top, endPoint: .bottom))
          }
          .overlay { Capsule().strokeBorder(.black.opacity(0.65), lineWidth: 4) }
          .overlay { Capsule().strokeBorder(TableTheme.rim, lineWidth: 2) }
          .shadow(color: .black.opacity(0.77), radius: 3, y: 3)
      }
      .contentShape(Capsule())
      .saturation(enabled ? 1 : 0.25)
      .opacity(enabled ? 1 : 0.6)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .brightness(configuration.isPressed ? -0.10 : 0)
  }
}

struct BrassIcon: View {
  let symbol: String
  let diameter: CGFloat

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: diameter * 0.51, weight: .semibold))
      .foregroundStyle(TableTheme.gold)
      .shadow(color: .black, radius: 1.4, y: 1)
      .frame(width: diameter, height: diameter)
      .background {
        TableArt("hide").clipShape(Circle())
          .overlay { Circle().strokeBorder(.black.opacity(0.9), lineWidth: 5) }
          .overlay { Circle().strokeBorder(TableTheme.rim, lineWidth: 3) }
          .shadow(color: .black.opacity(0.9), radius: 4, y: 3)
      }
      .contentShape(Circle())
  }
}
