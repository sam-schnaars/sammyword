import SwiftUI

/// Pixel bursts: a handful of small 8x8 pixel icons pop out of whatever you
/// just did (a word in Word Hunt, a right answer, the invite you sent), picked
/// at random from that game's set in `Resources/bursts.json`, byte-identical
/// to the web's `src/bursts.json`. Restrained: 5 or so icons, under a second,
/// then gone, with a light haptic tap. Mirrors src/burst.js.
///
///     someView.burst(.wordHunt, on: game.found.count)   // when a value changes
///     someButton.burstOnTap(.randomCafe)                 // when tapped
struct BurstIcon: Decodable, Equatable {
    let name: String
    let games: [String]
    let rows: [String]
}

enum Bursts {
    private struct File: Decodable {
        let palette: [String: String]
        let icons: [BurstIcon]
    }

    private static let file: (palette: [Character: UInt], icons: [BurstIcon]) = {
        guard let url = Bundle.main.url(forResource: "bursts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data)
        else { return ([:], []) }
        var palette: [Character: UInt] = [:]
        for (k, v) in f.palette {
            if let ch = k.first, let hex = UInt(v.dropFirst(), radix: 16) { palette[ch] = hex }
        }
        return (palette, f.icons)
    }()

    static var palette: [Character: UInt] { file.palette }

    /// The game's own icons (twice as likely), then a few that fit anywhere.
    static func pool(_ game: Game) -> [BurstIcon] {
        let key = game.rawValue
        let own = file.icons.filter { $0.games.contains(key) }
        let any = file.icons.filter { $0.games.contains("*") && !$0.games.contains(key) }
        return own.isEmpty ? any : own + own + any
    }

    static func pick(_ game: Game, _ n: Int) -> [BurstIcon] {
        let p = pool(game)
        var out: [BurstIcon] = []
        var tries = 0
        while out.count < n, tries < 50, let icon = p.randomElement() {
            tries += 1
            if !out.contains(icon) { out.append(icon) }
        }
        return out
    }

    static func art(_ icon: BurstIcon) -> PixelArt {
        PixelArt(rows: icon.rows, palette: palette)
    }
}

/// The live particles, drawn by `BurstOverlay` over the whole screen.
final class BurstCenter: ObservableObject {
    static let shared = BurstCenter()

    struct Particle: Identifiable {
        let id = UUID()
        let art: PixelArt
        let origin: CGPoint      // global coordinates
        let offset: CGSize       // where it flies to
        let rotation: Double
        let duration: Double
        let delay: Double
    }

    @Published private(set) var particles: [Particle] = []

    /// Pop `count` of the game's icons out of a point (global coordinates).
    func fire(at point: CGPoint, game: Game, count: Int = 5) {
        Haptics.burst()
        let icons = Bursts.pick(game, count)
        let n = icons.count
        let new: [Particle] = icons.enumerated().map { i, icon in
            // Fan out upward (the same spread as burst.js).
            let spread = 110.0 / Double(max(n - 1, 1))
            let deg = -90 + (Double(i) - Double(n - 1) / 2) * spread + Double.random(in: -9...9)
            let a = deg * .pi / 180
            let d = Double.random(in: 46...80)
            return Particle(art: Bursts.art(icon), origin: point,
                            offset: CGSize(width: cos(a) * d, height: sin(a) * d),
                            rotation: Double.random(in: -25...25),
                            duration: Double.random(in: 0.72...0.98),
                            delay: Double(i) * 0.022)
        }
        particles.append(contentsOf: new)
        let ids = Set(new.map(\.id))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            self?.particles.removeAll { ids.contains($0.id) }
        }
    }
}

/// Sits on top of everything (see RootView); never takes touches.
struct BurstOverlay: View {
    @ObservedObject private var center = BurstCenter.shared

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                ForEach(center.particles) { p in
                    BurstParticleView(p: p)
                        .position(x: p.origin.x - origin.x, y: p.origin.y - origin.y)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BurstParticleView: View {
    let p: BurstCenter.Particle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0   // 0 start, 1 out, 2 falling away

    var body: some View {
        let o = p.offset
        let pos: CGSize = reduceMotion ? .zero
            : phase == 0 ? .zero
            : phase == 1 ? CGSize(width: o.width * 0.6, height: o.height * 0.6)
            : CGSize(width: o.width, height: o.height + 26)
        PixelSprite(art: p.art, scale: 3)
            .scaleEffect(phase == 0 ? 0.3 : phase == 1 ? 1.1 : 0.9)
            .rotationEffect(.degrees(reduceMotion ? 0 : phase == 0 ? 0 : phase == 1 ? p.rotation * 0.4 : p.rotation))
            .opacity(phase == 0 ? 0 : phase == 1 ? 1 : 0)
            .offset(pos)
            .onAppear {
                let first = p.duration * 0.25
                DispatchQueue.main.asyncAfter(deadline: .now() + p.delay) {
                    withAnimation(.timingCurve(0.2, 0.7, 0.35, 1, duration: first)) { phase = 1 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + first) {
                        withAnimation(.timingCurve(0.3, 0, 0.6, 1, duration: p.duration - first)) { phase = 2 }
                    }
                }
            }
    }
}

private struct BurstOnChange<T: Equatable>: ViewModifier {
    let game: Game
    let trigger: T
    let count: Int
    var only: (T) -> Bool = { _ in true }
    @State var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { frame = g.frame(in: .global) }
                    .onChange(of: g.frame(in: .global)) { frame = $0 }
            })
            .onChange(of: trigger) { value in
                guard only(value) else { return }
                BurstCenter.shared.fire(at: CGPoint(x: frame.midX, y: frame.midY), game: game, count: count)
            }
    }
}

private struct BurstOnTap: ViewModifier {
    let game: Game
    let count: Int
    @State var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { frame = g.frame(in: .global) }
                    .onChange(of: g.frame(in: .global)) { frame = $0 }
            })
            .simultaneousGesture(TapGesture().onEnded {
                BurstCenter.shared.fire(at: CGPoint(x: frame.midX, y: frame.midY), game: game, count: count)
            })
    }
}

extension View {
    /// Burst the game's icons out of this view whenever `trigger` changes.
    func burst<T: Equatable>(_ game: Game, on trigger: T, count: Int = 5) -> some View {
        modifier(BurstOnChange(game: game, trigger: trigger, count: count))
    }

    /// Burst the game's icons out of this view when `condition` turns true.
    func burst(_ game: Game, when condition: Bool, count: Int = 5) -> some View {
        modifier(BurstOnChange(game: game, trigger: condition, count: count, only: { $0 }))
    }

    /// Burst the game's icons out of this view when it's tapped.
    func burstOnTap(_ game: Game, count: Int = 4) -> some View {
        modifier(BurstOnTap(game: game, count: count))
    }
}
