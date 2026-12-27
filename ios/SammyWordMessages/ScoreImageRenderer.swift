import UIKit

extension UIColor {
    convenience init(hex: UInt, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// Bubble previews for results, one look per game. Drawing glue (UIKit), kept
/// apart from `MessagesViewController` so it can be rendered on its own.
enum ScoreImageRenderer {
    static func image(for payload: ScorePayload, size: CGFloat = 320) -> UIImage {
        switch payload.game {
        case .wordHunt: return wordHunt(payload, size: size)
        case .flagMatch: return flagMatch(payload, size: size)
        case .captionMeme: return captionMeme(payload, size: size)
        case .spaceFacts: return spaceFacts(payload, size: size)
        case .screenplay: return screenplay(payload, size: size)
        case .books: return books(payload, size: size)
        case .synillion: return synillion(payload, size: size)
        case .randomCafe: return randomCafe(payload, size: size)
        case .magnitudle: return magnitudle(payload, size: size)
        case .hundredOfUs: return hundredOfUs(payload, size: size)
        }
    }

    // MARK: Our games (the sleek look, like the app)

    /// White, with the signature green → teal → lavender band along the top
    /// and the faintest pastel wash at the bottom.
    private static func dusk(_ cg: CGContext, _ size: CGFloat) {
        UIColor.white.setFill()
        cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
        let colors = [UIColor(hex: 0x6FB98A).cgColor, UIColor(hex: 0x36A3A0).cgColor, UIColor(hex: 0x9B8CF2).cgColor] as CFArray
        let wash = [UIColor(hex: 0xD6EEDD, alpha: 0).cgColor, UIColor(hex: 0xE3DDFC, alpha: 0.45).cgColor] as CFArray
        let space = CGColorSpaceCreateDeviceRGB()
        if let g = CGGradient(colorsSpace: space, colors: wash, locations: [0, 1]) {
            cg.drawLinearGradient(g, start: CGPoint(x: 0, y: size * 0.6), end: CGPoint(x: 0, y: size), options: [])
        }
        if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.5, 1]) {
            cg.saveGState()
            cg.clip(to: CGRect(x: 0, y: 0, width: size, height: size * 0.014))
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: size, y: 0), options: [])
            cg.restoreGState()
        }
    }

    /// A super round box, white with a hairline, or tinted for right / wrong /
    /// featured. Takes the old pixel palettes so the callers stay the same.
    private static func pixelBox(_ cg: CGContext, _ r: CGRect, fill: UInt, light: UInt, dark: UInt, step s: CGFloat) {
        let (bg, line): (UInt, UInt)
        switch fill {
        case 0x2E9E5B: (bg, line) = (0xEEF8F1, 0x6FB98A)   // right
        case 0xB83A44: (bg, line) = (0xFEF2F2, 0xFCA5A5)   // wrong
        case 0x1C173B: (bg, line) = (0xF4F4F5, 0xE4E4E7)   // empty
        case 0x241E4A: (bg, line) = (0xFFFFFF, 0x36A3A0)   // featured
        default:       (bg, line) = (0xFFFFFF, 0xD4D4D8)   // a tile
        }
        let radius = min(min(r.width, r.height) * 0.28, 26)
        let path = UIBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: radius)
        UIColor(hex: bg).setFill(); path.fill()
        UIColor(hex: line).setStroke(); path.lineWidth = 1.5; path.stroke()
    }

    /// Big numbers and headings: the serif, like the app's sleek titles.
    private static func serifFont(_ pt: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize: pt, weight: .regular)
        return base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: pt) } ?? base
    }

    // Teal accent, ink and a soft gray (the names are from the pixel days).
    private static let gold = UIColor(hex: 0x36A3A0), cream = UIColor(hex: 0x111111), lilac = UIColor(hex: 0x71717A)

    /// Word Hunt: the score in big type and the best words as tiles.
    static func wordHunt(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            let title = "WORD HUNT" + (payload.day.map { " · DAY \($0)" } ?? "")
            text(title, .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.07, width: size, height: size * 0.09), kern: 2)
            guard let score = payload.score else {
                text("Today's\nletters", serifFont(size * 0.12), cream,
                     CGRect(x: 0, y: size * 0.3, width: size, height: size * 0.32))
                return
            }
            text(String(score), serifFont(size * 0.24), cream,
                 CGRect(x: 0, y: size * 0.17, width: size, height: size * 0.3))
            // The best words as little letter tiles.
            let words = Array(payload.marks.prefix(3))
            let tile = size * 0.075, gap = size * 0.012
            for (row, word) in words.enumerated() {
                let letters = Array(word.uppercased().prefix(10))
                let w = CGFloat(letters.count) * (tile + gap) - gap
                var x = (size - w) / 2
                let y = size * 0.5 + CGFloat(row) * (tile + gap * 3)
                for ch in letters {
                    pixelBox(cg, CGRect(x: x, y: y, width: tile, height: tile),
                             fill: 0x4A4870, light: 0x77749E, dark: 0x2A2848, step: size * 0.008)
                    text(String(ch), .systemFont(ofSize: tile * 0.6, weight: .semibold), cream,
                         CGRect(x: x, y: y + tile * 0.12, width: tile, height: tile))
                    x += tile + gap
                }
            }
            text("\(payload.senderName.map { "\($0) scored" } ?? "My score") · can you beat it?",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.04, y: size * 0.86, width: size * 0.92, height: size * 0.08))
        }
    }

    /// Flag Match: flags right out of 12, as a row of lit-up flag squares.
    static func flagMatch(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            let title = "FLAG MATCH" + (payload.day.map { " · DAY \($0)" } ?? "")
            text(title, .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.07, width: size, height: size * 0.09), kern: 2)
            guard let score = payload.score else {
                text("Today's\nflags", serifFont(size * 0.12), cream,
                     CGRect(x: 0, y: size * 0.3, width: size, height: size * 0.32))
                return
            }
            text("\(score)", serifFont(size * 0.26), cream,
                 CGRect(x: size * 0.02, y: size * 0.17, width: size * 0.56, height: size * 0.32), align: .right)
            text("/\(Flags.questions)", .systemFont(ofSize: size * 0.08, weight: .semibold), gold,
                 CGRect(x: size * 0.6, y: size * 0.36, width: size * 0.36, height: size * 0.1), align: .left)
            let n = Flags.questions, gap = size * 0.014
            let w = (size * 0.84 - gap * CGFloat(n - 1)) / CGFloat(n)
            for i in 0..<n {
                let r = CGRect(x: size * 0.08 + CGFloat(i) * (w + gap), y: size * 0.6, width: w, height: w * 1.4)
                if i < score {
                    pixelBox(cg, r, fill: 0x2E9E5B, light: 0x7BE89A, dark: 0x16603A, step: size * 0.006)
                } else {
                    pixelBox(cg, r, fill: 0x1C173B, light: 0x302A62, dark: 0x120E2A, step: size * 0.006)
                }
            }
            text("\(payload.senderName.map { "\($0) named" } ?? "I named") \(score) · can you beat it?",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.04, y: size * 0.84, width: size * 0.92, height: size * 0.08))
        }
    }

    /// Caption the Meme: today's meme in a gold frame with the caption in
    /// meme lettering across its bottom, then the day and a nudge to reply.
    static func captionMeme(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            let day = payload.day ?? Daily.number()
            // The picture's box: the real template, fitted into the top 72%,
            // or the pixel stand-in as a square when it isn't loaded.
            let picture: CGRect
            if let photo = MemeImages.image(day: day), photo.size.width > 0, photo.size.height > 0 {
                let maxW = size * 0.88, maxH = size * 0.68
                let k = min(maxW / photo.size.width, maxH / photo.size.height)
                let w = photo.size.width * k, h = photo.size.height * k
                picture = CGRect(x: (size - w) / 2, y: size * 0.05 + (maxH - h) / 2, width: w, height: h)
                pixelBox(cg, picture.insetBy(dx: -size * 0.025, dy: -size * 0.025),
                         fill: 0x241E4A, light: 0xFFC94A, dark: 0xB5762A, step: size * 0.01)
                photo.draw(in: picture)
            } else {
                let art = Caption.meme(day: day).art
                let cell = (size * 0.66 / CGFloat(art.width)).rounded(.down)
                let side = cell * CGFloat(art.width)
                picture = CGRect(x: (size - side) / 2, y: size * 0.06, width: side, height: side)
                pixelBox(cg, picture.insetBy(dx: -size * 0.025, dy: -size * 0.025),
                         fill: 0x241E4A, light: 0xFFC94A, dark: 0xB5762A, step: size * 0.01)
                for (y, row) in art.rows.enumerated() {
                    for (x, ch) in row.enumerated() {
                        guard let hex = art.palette[ch] else { continue }
                        UIColor(hex: hex).setFill()
                        cg.fill(CGRect(x: picture.minX + CGFloat(x) * cell, y: picture.minY + CGFloat(y) * cell,
                                       width: cell + 0.5, height: cell + 0.5))
                    }
                }
            }
            let origin = picture.origin, side = picture.width
            if let caption = payload.captionText {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                let font = UIFont.systemFont(ofSize: size * (caption.count > 40 ? 0.05 : 0.065), weight: .black)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: UIColor.white, .strokeColor: UIColor.black,
                    .strokeWidth: -6, .paragraphStyle: style,
                ]
                let str = NSAttributedString(string: caption.uppercased(), attributes: attrs)
                let box = CGRect(x: origin.x + size * 0.02, y: 0, width: side - size * 0.04, height: picture.height)
                let h = str.boundingRect(with: box.size, options: [.usesLineFragmentOrigin], context: nil).height
                str.draw(in: CGRect(x: box.minX, y: picture.maxY - h - size * 0.02, width: box.width, height: h + 2))
            }
            let headline = "CAPTION THE ART #\(day)"
            let foot = payload.captionText == nil
                ? "write a caption"
                : "\(payload.senderName.map { "\($0)'s" } ?? "my") caption · write yours"
            text(headline, .systemFont(ofSize: size * 0.055, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.78, width: size, height: size * 0.08), kern: 1.5)
            text(foot, .systemFont(ofSize: size * 0.045, weight: .semibold), cream,
                 CGRect(x: 0, y: size * 0.87, width: size, height: size * 0.08), kern: 0.5)
        }
    }

    /// Scroll Recall: the score out of 5 and a square per question, green
    /// when remembered.
    static func spaceFacts(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            let title = "SPACE FACTS" + (payload.day.map { " · DAY \($0)" } ?? "")
            text(title, .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.07, width: size, height: size * 0.09), kern: 2)
            guard let score = payload.score else {
                text("Today's\nquiz", serifFont(size * 0.12), cream,
                     CGRect(x: 0, y: size * 0.3, width: size, height: size * 0.32))
                return
            }
            text("\(score)", serifFont(size * 0.26), cream,
                 CGRect(x: size * 0.02, y: size * 0.17, width: size * 0.56, height: size * 0.32), align: .right)
            text("/\(SpaceFacts.perDay)", .systemFont(ofSize: size * 0.08, weight: .semibold), gold,
                 CGRect(x: size * 0.6, y: size * 0.36, width: size * 0.36, height: size * 0.1), align: .left)
            let n = SpaceFacts.perDay
            let marks = payload.marks.count == n ? payload.marks : Array(repeating: "", count: n)
            let gap = size * 0.02, w = (size * 0.84 - gap * CGFloat(n - 1)) / CGFloat(n)
            for (i, m) in marks.enumerated() {
                let r = CGRect(x: size * 0.08 + CGFloat(i) * (w + gap), y: size * 0.62, width: w, height: w)
                if m == "1" {
                    pixelBox(cg, r, fill: 0x2E9E5B, light: 0x7BE89A, dark: 0x16603A, step: size * 0.006)
                } else {
                    pixelBox(cg, r, fill: 0xB83A44, light: 0xF07A84, dark: 0x6E1A22, step: size * 0.006)
                }
            }
            text("\(payload.senderName.map { "\($0) got" } ?? "I got") \(score) · can you beat it?",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.04, y: size * 0.84, width: size * 0.92, height: size * 0.08))
        }
    }

    /// Random Cafe: the cafe, when, and where to meet.
    static func randomCafe(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            guard let m = payload.meetup else {
                text("RANDOM\nCAFE", serifFont(size * 0.12), cream,
                     CGRect(x: 0, y: size * 0.3, width: size, height: size * 0.32))
                return
            }
            text(m.going ? "I'M IN ☕" : "RANDOM CAFE ☕", .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.08, width: size, height: size * 0.09), kern: 2)
            text(m.cafe, .systemFont(ofSize: size * 0.09, weight: .black), cream,
                 CGRect(x: size * 0.06, y: size * 0.22, width: size * 0.88, height: size * 0.26))
            text(m.whenText, .systemFont(ofSize: size * 0.06, weight: .semibold), cream,
                 CGRect(x: 0, y: size * 0.52, width: size, height: size * 0.09))
            if !m.spot.isEmpty {
            text("Meet: \(m.spot)", .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.05, y: size * 0.63, width: size * 0.9, height: size * 0.08))
            }
            if !m.address.isEmpty {
                text(m.address, .systemFont(ofSize: size * 0.045), lilac,
                     CGRect(x: size * 0.05, y: size * 0.73, width: size * 0.9, height: size * 0.08))
            }
            text(m.going ? "See you there" : "Tap to see the plan · you in?", .systemFont(ofSize: size * 0.05, weight: .semibold), gold,
                 CGRect(x: size * 0.04, y: size * 0.87, width: size * 0.92, height: size * 0.08))
        }
    }

    /// Synillion: today's score out of 100 and a line of marks per set.
    static func synillion(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            text("SYNILLION" + (payload.day.map { " · DAY \($0)" } ?? ""),
                 .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.07, width: size, height: size * 0.09), kern: 2)
            guard let score = payload.score else {
                text("Today's\nwords", serifFont(size * 0.12), cream,
                     CGRect(x: 0, y: size * 0.3, width: size, height: size * 0.32))
                return
            }
            text("\(score)/100", serifFont(size * 0.13), cream,
                 CGRect(x: 0, y: size * 0.2, width: size, height: size * 0.17))
            text("TODAY", .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: 0, y: size * 0.37, width: size, height: size * 0.07), kern: 3)
            let lines = Array(payload.marks.prefix(5))
            let rowH = size * 0.075
            for (i, line) in lines.enumerated() {
                text(line, .systemFont(ofSize: size * 0.06), cream,
                     CGRect(x: 0, y: size * 0.47 + CGFloat(i) * rowH, width: size, height: rowH))
            }
            text("\(payload.senderName ?? "I") scored \(score)/100 · can you beat it?",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.04, y: size * 0.87, width: size * 0.92, height: size * 0.08))
        }
    }

    /// Book Club: a book on the dusk sky with its title, the part just read,
    /// and the reader's streak.
    static func books(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            text("BOOK CLUB" + (payload.day.map { " · DAY \($0)" } ?? ""),
                 .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.05, width: size, height: size * 0.09), kern: 2)
            // The book: a cover with a spine shadow and a gold band.
            let cover = CGRect(x: size * 0.3, y: size * 0.16, width: size * 0.4, height: size * 0.56)
            UIColor(white: 0, alpha: 0.07).setFill()
            cg.fill(cover.offsetBy(dx: size * 0.018, dy: size * 0.018))
            UIColor(hex: 0x7A2E2E).setFill()
            cg.fill(cover)
            UIColor(white: 0, alpha: 0.25).setFill()
            cg.fill(CGRect(x: cover.minX, y: cover.minY, width: size * 0.03, height: cover.height))
            UIColor(hex: 0xFFC94A).setFill()
            cg.fill(CGRect(x: cover.minX + size * 0.03, y: cover.minY + size * 0.08, width: cover.width - size * 0.03, height: size * 0.012))
            let serif = UIFont(name: "Georgia-Bold", size: size * 0.05) ?? .boldSystemFont(ofSize: size * 0.05)
            text(payload.title ?? "A great book", serif, UIColor(hex: 0xF6EEDC),  // cream on the red cover
                
                 CGRect(x: cover.minX + size * 0.05, y: cover.minY + size * 0.14, width: cover.width - size * 0.08,
                        height: cover.height - size * 0.18), align: .left)
            if let score = payload.score {
                let streak = payload.marks.first.flatMap { Int($0) } ?? 0
                text("PART \(score)" + (streak > 1 ? " · \(streak) DAYS" : ""),
                     serifFont(size * 0.065),
                     UIColor(hex: 0xFF7A3B), CGRect(x: 0, y: size * 0.76, width: size, height: size * 0.09), kern: 1)
            }
            text("\(payload.senderName.map { "\($0) read" } ?? "I read") today · read along",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.04, y: size * 0.87, width: size * 0.92, height: size * 0.08))
        }
    }

    /// Screenplay: a white script page on the dusk sky with the title, the
    /// sender's latest line in Courier, and how many lines they wrote today.
    static func screenplay(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            dusk(cg, size)
            let header = "SCREENPLAY" + (payload.day.map { " · DAY \($0)" } ?? "")
            text(header, .systemFont(ofSize: size * 0.06, weight: .semibold), gold,
                 CGRect(x: 0, y: size * 0.05, width: size, height: size * 0.09), kern: 2)
            // The page, with a folded corner.
            let page = CGRect(x: size * 0.12, y: size * 0.16, width: size * 0.76, height: size * 0.6)
            UIColor(white: 0, alpha: 0.07).setFill()
            cg.fill(page.offsetBy(dx: size * 0.015, dy: size * 0.015))
            UIColor.white.setFill()
            cg.fill(page)
            UIColor(hex: 0xE4E4E7).setStroke()
            cg.stroke(page.insetBy(dx: 0.5, dy: 0.5), width: 1)
            let courier = { (pt: CGFloat, bold: Bool) -> UIFont in
                UIFont(name: bold ? "Courier-Bold" : "Courier", size: pt)
                    ?? .monospacedSystemFont(ofSize: pt, weight: bold ? .bold : .regular)
            }
            let ink = UIColor(hex: 0x111111)
            let title = (payload.title?.isEmpty == false ? payload.title! : "Untitled").uppercased()
            text(title, courier(size * 0.052, true), ink,
                 CGRect(x: page.minX + size * 0.04, y: page.minY + size * 0.05, width: page.width - size * 0.08,
                        height: size * 0.07))
            UIColor(hex: 0x111111).setFill()
            cg.fill(CGRect(x: page.midX - size * 0.12, y: page.minY + size * 0.115, width: size * 0.24, height: 1.5))
            let line = payload.captionText ?? "INT. A NEW SCENE - DAY"
            text(line, courier(size * (line.count > 60 ? 0.04 : 0.048), false), ink,
                 CGRect(x: page.minX + size * 0.06, y: page.minY + size * 0.17, width: page.width - size * 0.12,
                        height: page.height - size * 0.2), align: .left)
            if let score = payload.score {
                text(score == 1 ? "+1 LINE" : "+\(score) LINES", serifFont(size * 0.07),
                     cream, CGRect(x: 0, y: size * 0.78, width: size, height: size * 0.09), kern: 1)
            }
            text("\(payload.senderName.map { "\($0) wrote" } ?? "I wrote") today · your scene",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), lilac,
                 CGRect(x: size * 0.04, y: size * 0.88, width: size * 0.92, height: size * 0.08))
        }
    }

    // MARK: Web games

    /// Shared text helper for the renderers below.
    private static func text(_ string: String, _ font: UIFont, _ color: UIColor, _ rect: CGRect,
                             align: NSTextAlignment = .center, kern: CGFloat = 0) {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        NSAttributedString(string: string, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: style, .kern: kern,
        ]).draw(in: rect)
    }

    /// Magnitudle: the site's near-black and signal red, the score out of 100
    /// in huge type, and a ten-notch meter filled to the score.
    static func magnitudle(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            let red = UIColor(hex: 0xE5484D), dim = UIColor(hex: 0x8A8F98)
            UIColor(hex: 0x0F1115).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
            // Faint powers-of-ten ruler along the top.
            for i in 0...20 {
                let x = size * 0.06 + CGFloat(i) * size * 0.044
                UIColor(white: 1, alpha: i % 5 == 0 ? 0.22 : 0.09).setFill()
                cg.fill(CGRect(x: x, y: size * 0.05, width: 1.5, height: size * (i % 5 == 0 ? 0.05 : 0.03)))
            }

            let title = "🧮 MAGNITUDLE" + (payload.day.map { " #\($0)" } ?? "")
            text(title, .monospacedSystemFont(ofSize: size * 0.058, weight: .heavy), .white,
                 CGRect(x: 0, y: size * 0.13, width: size, height: size * 0.09), kern: 1.5)

            guard let score = payload.score else {
                text("Today's\nquestion", .systemFont(ofSize: size * 0.12, weight: .black), .white,
                     CGRect(x: 0, y: size * 0.32, width: size, height: size * 0.32))
                text("one guess · tap to play", .systemFont(ofSize: size * 0.055, weight: .semibold), dim,
                     CGRect(x: 0, y: size * 0.7, width: size, height: size * 0.08))
                return
            }

            // A perfect 100 is three digits wide; shrink it so it never wraps.
            text(String(score), .monospacedDigitSystemFont(ofSize: size * (score >= 100 ? 0.25 : 0.32), weight: .black), .white,
                 CGRect(x: size * 0.02, y: size * 0.22, width: size * 0.66, height: size * 0.4), align: .right)
            text("/100", .monospacedSystemFont(ofSize: size * 0.075, weight: .bold), red,
                 CGRect(x: size * 0.7, y: size * 0.45, width: size * 0.28, height: size * 0.1), align: .left)

            // Ten notches, lit up to the score.
            let lit = Int((Double(score) / 10).rounded())
            let gap = size * 0.014, w = (size * 0.8 - gap * 9) / 10
            for i in 0..<10 {
                (i < lit ? red : UIColor(white: 1, alpha: 0.12)).setFill()
                let r = CGRect(x: size * 0.1 + CGFloat(i) * (w + gap), y: size * 0.68, width: w, height: size * 0.07)
                UIBezierPath(roundedRect: r, cornerRadius: 3).fill()
            }

            text("\(payload.senderName.map { "\($0) scored" } ?? "My score") · can you beat it?",
                 .systemFont(ofSize: size * 0.05, weight: .semibold), dim,
                 CGRect(x: size * 0.04, y: size * 0.84, width: size * 0.92, height: size * 0.08))
        }
    }

    /// 100 of Us: a crowd of 100 dots. Dots up to the real answer are filled,
    /// the stretch between guess and answer is the miss, and the headline is
    /// how far off it was.
    static func hundredOfUs(_ payload: ScorePayload, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            let ink = UIColor(hex: 0x1D2433), teal = UIColor(hex: 0x1F8A70),
                coral = UIColor(hex: 0xF0904A), empty = UIColor(hex: 0xDCD5C8)
            UIColor(hex: 0xF6F1E7).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: size, height: size))

            let title = "🌍 100 OF US" + (payload.day.map { " · DAY \($0)" } ?? "")
            text(title, .monospacedSystemFont(ofSize: size * 0.052, weight: .heavy), ink,
                 CGRect(x: 0, y: size * 0.05, width: size, height: size * 0.08), kern: 1.2)

            let guess = payload.marks.first.flatMap { Int($0) }
            let answer = payload.marks.dropFirst().first.flatMap { Int($0) }
            let headline = payload.score == nil ? "How many of us…?"
                : payload.score == 0 ? "Spot on!" : "Off by \(payload.score!)"
            text(headline, .systemFont(ofSize: size * 0.105, weight: .black), ink,
                 CGRect(x: 0, y: size * 0.13, width: size, height: size * 0.14))

            // The crowd: 10 × 10, filled in reading order.
            let grid = size * 0.5, pitch = grid / 10, dot = pitch * 0.72
            let ox = (size - grid) / 2, oy = size * 0.29
            for i in 0..<100 {
                let n = i + 1
                let color: UIColor
                if let g = guess, let a = answer {
                    color = n <= min(g, a) ? teal : (n <= max(g, a) ? coral : empty)
                } else {
                    color = empty
                }
                color.setFill()
                let x = ox + CGFloat(i % 10) * pitch + (pitch - dot) / 2
                let y = oy + CGFloat(i / 10) * pitch + (pitch - dot) / 2
                cg.fillEllipse(in: CGRect(x: x, y: y, width: dot, height: dot))
            }

            let foot: String
            if let g = guess, let a = answer {
                foot = "\(payload.senderName ?? "I") guessed \(g) · really \(a)"
            } else {
                foot = "tap to play today's question"
            }
            text(foot, .systemFont(ofSize: size * 0.05, weight: .semibold), ink.withAlphaComponent(0.75),
                 CGRect(x: size * 0.04, y: size * 0.84, width: size * 0.92, height: size * 0.08))
        }
    }

}
