import SwiftUI

/// Sleek: the metallic redesign, opt-in (Pixel stays the default). Saved per
/// device as "sw-theme" = "sleek" | "pixel", the same key the web app uses.
///
/// Nothing on a screen knows about it: the pixel kit's primitives
/// (`PixelText`, `PixelSprite`, `PixelBox`/`pixelBox`, `PixelButtonStyle`,
/// `PixelDisc`, `PixelSky` and `Pixel`'s colors and fonts) check `Look.sleek`
/// and draw the metallic version instead. The root views rebuild when the
/// setting changes. Chat bubbles (`ScoreImageRenderer`) keep the pixel art,
/// since friends may be on either look. Mirrors `src/sleek.css`.
///
/// The material language: a graphite sky, brushed-steel panels with a hairline
/// top highlight, polished-chrome primary buttons, chrome lettering for big
/// titles, and gold leaf for what matters most on a screen (the game of the
/// day, streaks). All gradients and SF Symbols, no images.
enum Look {
    static let key = "sw-theme"
    static var sleek: Bool { UserDefaults.standard.string(forKey: key) == "sleek" }
}

enum Metal {
    static let bg0 = Color(hex: 0x08090B)
    static let bg1 = Color(hex: 0x14161B)
    static let text = Color(hex: 0xEEF1F5)
    static let dim = Color(hex: 0xA3AAB5)
    static let ink = Color(hex: 0x0D0F13)
    static let onChrome = Color(hex: 0x15171C)
    static let goldTone = Color(hex: 0xF0D27A)
    static let goldDeep = Color(hex: 0x6B5320)
    static let good = Color(hex: 0x9BE7BD)

    static let chrome = LinearGradient(stops: [
        .init(color: Color(hex: 0xFBFCFD), location: 0),
        .init(color: Color(hex: 0xDFE3E8), location: 0.3),
        .init(color: Color(hex: 0xA9B0BA), location: 0.5),
        .init(color: Color(hex: 0xC9CED6), location: 0.64),
        .init(color: Color(hex: 0xF1F3F6), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    static let chromeText = LinearGradient(stops: [
        .init(color: .white, location: 0),
        .init(color: Color(hex: 0xE8EBEF), location: 0.38),
        .init(color: Color(hex: 0x9AA2AD), location: 0.52),
        .init(color: Color(hex: 0xDFE3E8), location: 0.68),
        .init(color: Color(hex: 0xB9C0C9), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    static let goldText = LinearGradient(stops: [
        .init(color: Color(hex: 0xFFF6CF), location: 0),
        .init(color: Color(hex: 0xF0CF6C), location: 0.4),
        .init(color: Color(hex: 0xB98A25), location: 0.56),
        .init(color: Color(hex: 0xF6DC8C), location: 0.76),
        .init(color: Color(hex: 0xC99A35), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    static let gold = LinearGradient(colors: [
        Color(hex: 0xFFF2B8), Color(hex: 0xE9C45A), Color(hex: 0xA77A1C), Color(hex: 0xF2D47E), Color(hex: 0xB88A2A),
    ], startPoint: .topLeading, endPoint: .bottomTrailing)

    static let steel = LinearGradient(stops: [
        .init(color: Color(hex: 0x2C3038), location: 0),
        .init(color: Color(hex: 0x1E2128), location: 0.55),
        .init(color: Color(hex: 0x181A20), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    static let coinRim = AngularGradient(colors: [
        Color(hex: 0xE9EDF2), Color(hex: 0x8C939E), Color(hex: 0xF6F7F9), Color(hex: 0x6F7681),
        Color(hex: 0xD9DDE3), Color(hex: 0x9AA1AB), Color(hex: 0xE9EDF2),
    ], center: .center, angle: .degrees(210))

    static let fire = LinearGradient(colors: [Color(hex: 0xFFE3A3), Color(hex: 0xFF9A4A), Color(hex: 0xE0582E)],
                                     startPoint: .top, endPoint: .bottom)
}

/// What a box is made of in Sleek, read from its pixel palette.
enum MetalMaterial: Equatable {
    case steel, chrome, gold
    case tint(UInt)

    init(_ palette: PixelPalette) {
        switch palette.fillHex {
        case 0x3FBF6F: self = .chrome             // Pixel.button
        case 0x2E2358: self = .gold               // Pixel.featured
        case 0x241E4A, 0x1C173B, 0x4A4870: self = .steel   // Pixel.panel, Pixel.row, a Word Hunt tile
        case 0x7AB8F5: self = .tint(0xF0D27A)     // a selected Word Hunt tile: lit gold, like the web
        default: self = .tint(palette.fillHex)    // right/wrong answers…
        }
    }
}

/// Faint vertical grain: brushed metal.
struct BrushedGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            var x: CGFloat = 0
            while x < size.width {
                p.addRect(CGRect(x: x, y: 0, width: 1, height: size.height))
                x += 3
            }
            ctx.fill(p, with: .color(.white.opacity(0.018)))
        }
        .allowsHitTesting(false)
    }
}

/// The Sleek `PixelBox`: a rounded metal plate.
struct MetalBox: View {
    var material: MetalMaterial
    var step: CGFloat = 3
    var pressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(max(step * 5, 10), 22), style: .continuous)
        ZStack {
            switch material {
            case .chrome:
                shape.fill(Metal.chrome)
                shape.strokeBorder(Color.white.opacity(0.7), lineWidth: 1)
            case .gold:
                shape.fill(Metal.steel)
                shape.fill(RadialGradient(colors: [Metal.goldTone.opacity(0.14), .clear],
                                          center: .top, startRadius: 0, endRadius: 220))
                BrushedGrain().clipShape(shape)
                shape.strokeBorder(Metal.gold, lineWidth: 1.5)
            case .steel:
                shape.fill(Metal.steel)
                BrushedGrain().clipShape(shape)
                shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            case let .tint(hex):
                shape.fill(Metal.steel)
                shape.fill(Color(hex: hex).opacity(0.24))
                shape.strokeBorder(Color(hex: hex).opacity(0.85), lineWidth: 1)
            }
            // Hairline highlight along the top edge.
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(material == .chrome ? 0.9 : 0.16), .clear],
                                              startPoint: .top, endPoint: .center), lineWidth: 1)
        }
        .shadow(color: .black.opacity(pressed ? 0.35 : 0.6), radius: pressed ? 3 : 10, x: 0, y: pressed ? 1 : 7)
        .scaleEffect(pressed ? 0.98 : 1)
        .brightness(pressed ? -0.04 : 0)
        .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// Text inside a chrome button is set dark; `PixelButtonStyle` says so.
private struct OnChromeKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var onChrome: Bool {
        get { self[OnChromeKey.self] }
        set { self[OnChromeKey.self] = newValue }
    }
}

/// The Sleek `PixelText`: tight capitals in SF, chrome or gold leaf when big.
struct MetalText: View {
    let text: String
    let scale: CGFloat
    let color: Color
    let shadow: Bool
    @Environment(\.onChrome) private var onChrome

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: scale * 8.2, weight: scale >= 3 ? .heavy : .bold))
            .tracking(scale < 2.5 ? scale * 0.55 : -0.3)
            .foregroundStyle(fill)
            .shadow(color: .black.opacity(shadow && !onChrome ? 0.55 : 0), radius: 0, x: 0, y: 1)
            .lineLimit(1)
            .fixedSize()
    }

    private var fill: AnyShapeStyle {
        if onChrome { return AnyShapeStyle(Metal.onChrome) }
        if scale >= 2.5, color == Pixel.gold { return AnyShapeStyle(Metal.goldText) }
        if scale >= 3, color == Pixel.cream { return AnyShapeStyle(Metal.chromeText) }
        return AnyShapeStyle(color)
    }
}

/// The Sleek `PixelSprite` for art that has a symbol: game icons as SF
/// Symbols in a chrome coin; the flame as a hot gradient.
struct MetalIcon: View {
    let symbol: String
    let coin: Bool
    let side: CGFloat

    var body: some View {
        if coin {
            ZStack {
                Circle().fill(Metal.coinRim)
                Circle().fill(RadialGradient(colors: [.white.opacity(0.5), .clear], center: UnitPoint(x: 0.35, y: 0.28),
                                             startRadius: 0, endRadius: side * 0.35))
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0x2C3038), Color(hex: 0x101216)],
                                         center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: side * 0.4))
                    .padding(side * 0.12)
                    .shadow(color: .black.opacity(0.8), radius: 2, y: 1)
                Image(systemName: symbol)
                    .font(.system(size: side * 0.36, weight: .semibold))
                    .foregroundStyle(Metal.chromeText)
            }
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(0.6), radius: side * 0.08, y: side * 0.05)
        } else {
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Metal.fire)
                .frame(width: side * 0.8, height: side)
        }
    }
}

/// The Sleek `PixelSky`: graphite, lit softly from above.
struct MetalSky: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Metal.bg1, Metal.bg0], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0xBECADC).opacity(0.16), .clear],
                           center: UnitPoint(x: 0.5, y: -0.08), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Metal.goldTone.opacity(0.05), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 400)
        }
        .ignoresSafeArea()
    }
}

/// Pixel | Sleek switch, top right of the home screens.
struct LookToggle: View {
    @AppStorage(Look.key) private var look = "pixel"

    var body: some View {
        HStack(spacing: 2) {
            ForEach(["pixel", "sleek"], id: \.self) { option in
                let on = look == option
                Button {
                    look = option
                } label: {
                    Text(option == "pixel" ? "Pixel" : "Sleek")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(on ? Metal.onChrome : Metal.dim)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background {
                            if on {
                                Capsule().fill(option == "sleek" ? AnyShapeStyle(Metal.chrome) : AnyShapeStyle(Color(hex: 0xFFC94A)))
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Look")
    }
}

extension Game {
    /// The SF Symbol that stands in for this game's sprite in Sleek.
    var symbol: String {
        switch self {
        case .wordHunt: return "textformat.abc"
        case .flagMatch: return "flag.fill"
        case .captionMeme: return "photo.artframe"
        case .reels: return "play.rectangle.on.rectangle.fill"
        case .screenplay: return "film"
        case .books: return "books.vertical.fill"
        case .magnitudle: return "number"
        case .hundredOfUs: return "globe.americas.fill"
        }
    }
}
