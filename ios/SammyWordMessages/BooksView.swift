import SwiftUI

/// Book Club: a shelf of great free (public domain) books and a commitment to
/// read one short part (~7 minutes) a day. The club is this chat: everyone in
/// the conversation reads the same book at their own pace, sees each other's
/// place, and the club keeps a streak for every day someone read. Finishing a
/// part counts toward your Book Club streak; send it to the chat to nudge the
/// others. Mirrors `src/Books.jsx`.
struct BooksView: View {
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    private enum Screen: Equatable {
        case shelf
        case book(Int)
        case read(Int, Int)
    }

    private struct Done: Equatable {
        let part: Int
        let streak: Int
        let finished: Bool
    }

    @StateObject private var club: BookClub
    @State private var screen: Screen = .shelf
    @State private var done: Done?
    @State private var status: SendStatus = .idle
    @State private var inviteStatus: SendStatus = .idle
    @State private var error: String?
    @State private var confirmSwitch: Book?
    @AppStorage("sw-book-font") private var fontIndex = 1

    private static let fontSizes: [CGFloat] = [16, 18, 20, 23]
    private static let paper = Color(hex: 0xEFE6D2)
    private static let ink = Color(hex: 0x2B2116)
    private static let rust = Color(hex: 0x7A2E2E)
    private static let flame = Color(hex: 0xFF7A3B)

    init(incoming: ScorePayload?, session: GameSession, onHome: @escaping () -> Void) {
        self.incoming = incoming
        self.session = session
        self.onHome = onHome
        _club = StateObject(wrappedValue: BookClub(room: BookClub.room(chat: session.chatKey)))
    }

    var body: some View {
        Group {
            switch screen {
            case .shelf: shelfScreen
            case let .book(id): bookScreen(id)
            case let .read(id, n): readScreen(id, n)
            }
        }
        .task { await club.load() }
        .alert("Switch the club's book?", isPresented: Binding(get: { confirmSwitch != nil }, set: { if !$0 { confirmSwitch = nil } })) {
            Button("Switch") { if let b = confirmSwitch { commit(b) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everyone's place in \(club.current?.title ?? "the current book") is kept.")
        }
    }

    // MARK: Shelf

    private var shelfScreen: some View {
        VStack(spacing: 0) {
            GameHeader(game: .books, onHome: onHome) {
                PixelStat(label: "STREAK", value: "\(club.you?.streak ?? 0)")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let p = incoming, !session.incomingIsMine, p.score != nil { friendNote(p) }
                    if let book = club.current { clubCard(book) } else { intro }
                    if club.club != nil, club.current != nil { members }
                    if DailyStore.playerName.trimmingCharacters(in: .whitespaces).isEmpty {
                        NameField(prompt: "Your name, so the club knows who's reading")
                    }
                    PixelText("THE SHELF", scale: 2, color: Pixel.gold)
                    if let e = club.shelfError {
                        Text(e).font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                        PixelActionButton(title: "TRY AGAIN", palette: Pixel.row, scale: 2) { Task { await club.load() } }
                    } else if club.shelf.isEmpty {
                        Text("Dusting the shelf...").font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                        ForEach(club.shelf) { b in
                            Button { screen = .book(b.id) } label: {
                                BookCover(book: b)
                                    .overlay(alignment: .topTrailing) {
                                        if club.club?.book == b.id {
                                            PixelText("READING", scale: 1.2, color: Pixel.ink, shadow: nil)
                                                .padding(3).background(Pixel.gold).offset(x: 4, y: -6)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Every book here is free and public domain, from Project Gutenberg."
                         + (club.local ? " Offline: your place is saved on this phone." : ""))
                        .font(Pixel.mono(11))
                        .foregroundColor(Pixel.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 40)
            }
        }
    }

    private func friendNote(_ p: ScorePayload) -> some View {
        HStack(spacing: 8) {
            PixelText("★", scale: 2, color: Pixel.gold)
            Text("\(p.senderName ?? "A friend") \(p.brag) of \(p.title ?? "the book") today. Read along!")
                .font(Pixel.mono(13, .bold))
                .foregroundColor(Pixel.cream)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .pixelBox(Pixel.featured, step: 2)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Great books, 7 minutes a day")
                .font(.system(size: 20, weight: .bold, design: .serif))
                .foregroundColor(Pixel.gold)
            Text("Pick a book and commit to one short part a day. Everyone in this chat reads along at their own pace: you'll see each other's place, and the club keeps a streak.")
                .font(Pixel.mono(12))
                .foregroundColor(Pixel.cream)
                .fixedSize(horizontal: false, vertical: true)
            SendButton(title: "INVITE THIS CHAT", payload: ScorePayload(game: .books, score: nil, day: Daily.number()),
                       session: session, status: $inviteStatus)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(Pixel.panel, step: 3)
    }

    private func clubCard(_ book: Book) -> some View {
        let you = club.you
        let others = (club.club?.members ?? []).filter { $0.reader != you?.reader }
        let next = club.nextPart(book.id)
        return HStack(alignment: .top, spacing: 12) {
            Button { screen = .book(book.id) } label: { BookCover(book: book, small: true) }
                .buttonStyle(.plain)
                .frame(width: 84)
            VStack(alignment: .leading, spacing: 6) {
                Text(others.isEmpty ? "You committed to" : "This chat is reading")
                    .font(Pixel.mono(11)).foregroundColor(Pixel.muted)
                Text(book.title)
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundColor(Pixel.cream)
                    .fixedSize(horizontal: false, vertical: true)
                Text(placeText(book, you))
                    .font(Pixel.mono(12)).foregroundColor(Pixel.cream)
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        PixelSprite(art: PixelSprites.flame, scale: 2)
                        PixelText("\(you?.streak ?? 0)", scale: 2, color: Color(hex: 0xFFB13B))
                        Text("you").font(Pixel.mono(10)).foregroundColor(Pixel.muted)
                    }
                    if !club.local, !others.isEmpty {
                        HStack(spacing: 4) {
                            PixelText("\(club.club?.streak ?? 0)", scale: 2, color: Color(hex: 0xFFB13B))
                            Text("club").font(Pixel.mono(10)).foregroundColor(Pixel.muted)
                        }
                    }
                }
                PixelActionButton(title: you?.today == true ? "✓ READ PART \(next)" : "READ PART \(next)",
                                  scale: 2) { openPart(book.id, next) }
            }
        }
    }

    private func placeText(_ book: Book, _ you: ClubMember?) -> String {
        guard let read = you?.part, read > 0 else { return "One short part a day" }
        if let total = club.lengths[book.id] { return "You've read \(read) of \(total) parts" }
        return read == 1 ? "You've read 1 part" : "You've read \(read) parts"
    }

    private var members: some View {
        let you = club.you
        let others = (club.club?.members ?? []).filter { $0.reader != you?.reader }
        let rows = (you.map { [$0] } ?? []) + others
        return VStack(alignment: .leading, spacing: 6) {
            PixelText(others.isEmpty ? "JUST YOU SO FAR" : "\(others.count + 1) READING", scale: 2, color: Pixel.gold)
            ForEach(rows, id: \.reader) { m in
                let isYou = m.reader == you?.reader
                HStack(spacing: 8) {
                    Text(isYou ? "\(DailyStore.playerName.isEmpty ? "You" : DailyStore.playerName) (you)" : (m.name.isEmpty ? "Someone" : m.name))
                        .font(Pixel.mono(13, .bold)).foregroundColor(Pixel.cream).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(m.part > 0 ? "part \(m.part)" : "not started").font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                    Text(m.streak > 0 ? "🔥\(m.streak)" : "").font(Pixel.mono(12)).frame(width: 40, alignment: .trailing)
                    Text(m.today ? "✓" : "").font(Pixel.mono(13, .bold)).foregroundColor(Pixel.green).frame(width: 14)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .pixelBox(isYou ? Pixel.featured : Pixel.row, step: 2)
            }
            if others.isEmpty, !club.local {
                SendButton(title: "INVITE THIS CHAT",
                           payload: ScorePayload(game: .books, score: nil, day: Daily.number(), title: club.current?.title),
                           session: session, status: $inviteStatus)
            }
        }
    }

    // MARK: Book page

    @ViewBuilder
    private func bookScreen(_ id: Int) -> some View {
        if let book = club.book(id) {
            VStack(spacing: 0) {
                backBar(title: "BOOK CLUB") { screen = .shelf }
                ScrollView {
                    VStack(spacing: 10) {
                        BookCover(book: book).frame(width: 150).padding(.top, 8)
                        Text(book.title)
                            .font(.system(size: 26, weight: .bold, design: .serif))
                            .foregroundColor(Pixel.cream)
                            .multilineTextAlignment(.center)
                        Text("\(book.author) · \(book.yearText)").font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                        Text(book.blurb)
                            .font(.system(size: 16, design: .serif))
                            .foregroundColor(Pixel.cream)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(lengthText(book.id)).font(Pixel.mono(11)).foregroundColor(Pixel.gold)
                        if club.club?.book == id {
                            PixelActionButton(title: "CONTINUE · PART \(club.nextPart(id))", scale: 2) { openPart(id, club.nextPart(id)) }
                        } else {
                            PixelActionButton(title: club.club?.book == nil ? "COMMIT: A PART A DAY" : "SWITCH TO THIS BOOK", scale: 2) {
                                if club.club?.book == nil { commit(book) } else { confirmSwitch = book }
                            }
                            .disabled(club.busy)
                            .burstOnTap(.books)
                        }
                        Button { openPart(id, 1) } label: {
                            Text("Just peek at part 1").font(Pixel.mono(12, .bold)).foregroundColor(Pixel.gold).underline()
                        }
                        .buttonStyle(.plain)
                        if let error { Text(error).font(Pixel.mono(11)).foregroundColor(Color(hex: 0xF07A84)) }
                        Text("Free and public domain, from Project Gutenberg.").font(Pixel.mono(10)).foregroundColor(Pixel.muted)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 40)
                }
            }
            .task { await club.learnLength(id) }
        }
    }

    private func lengthText(_ id: Int) -> String {
        guard let total = club.lengths[id] else { return "Measuring..." }
        let months = Int((Double(total) / 30).rounded())
        return "\(total) parts · about 7 min each · " + (months > 1 ? "about \(months) months a part a day" : "about a month a part a day")
    }

    private func backBar(title: String, _ back: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Button(action: back) { PixelText("◀", scale: 2.5, color: Pixel.gold) }.buttonStyle(.plain)
            PixelText(title, scale: 2.5, color: Pixel.gold)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: Reader

    private func readScreen(_ id: Int, _ n: Int) -> some View {
        let total = club.part?.parts ?? club.lengths[id]
        let read = club.club?.book == id ? (club.you?.part ?? 0) : 0
        let size = Self.fontSizes[min(max(fontIndex, 0), Self.fontSizes.count - 1)]
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { screen = .shelf } label: { PixelText("◀", scale: 2.5, color: Pixel.gold) }.buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 2) {
                    Text(club.book(id)?.title ?? club.part?.book.title ?? "")
                        .font(.system(size: 15, weight: .bold, design: .serif)).foregroundColor(Pixel.cream).lineLimit(1)
                    Text("Part \(n)" + (total.map { " of \($0)" } ?? "") + (club.part.map { " · \($0.minutes) min" } ?? ""))
                        .font(Pixel.mono(11)).foregroundColor(Pixel.muted)
                }
                Spacer()
                Button { fontIndex = max(0, fontIndex - 1) } label: { PixelText("A-", scale: 1.8) }
                    .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2)).disabled(fontIndex == 0)
                Button { fontIndex = min(Self.fontSizes.count - 1, fontIndex + 1) } label: { PixelText("A+", scale: 1.8) }
                    .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2)).disabled(fontIndex == Self.fontSizes.count - 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            if let total {
                GeometryReader { g in
                    Rectangle().fill(Self.flame).frame(width: g.size.width * CGFloat(n) / CGFloat(max(total, 1)))
                }
                .frame(height: 4)
                .background(Color(hex: 0xD8CCB2))
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        page(n: n, size: size)
                        if club.part != nil { end(id: id, n: n, total: total, alreadyRead: n <= read) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 22)
                }
                .background(Self.paper)
                .onChange(of: n) { _ in proxy.scrollTo("top", anchor: .top) }
            }
        }
        .task(id: "\(id)-\(n)") { await club.open(id, n) }
    }

    @ViewBuilder
    private func page(n: Int, size: CGFloat) -> some View {
        if let e = club.partError {
            VStack(spacing: 10) {
                Text(e).font(.system(size: 15, design: .serif)).foregroundColor(Color(hex: 0xB23A3A)).multilineTextAlignment(.center)
                Button("Try again") { if case let .read(id, n) = screen { Task { await club.open(id, n) } } }
            }
            .frame(maxWidth: .infinity)
        } else if let p = club.part {
            VStack(alignment: .leading, spacing: size * 0.85) {
                if p.blocks.first?.h == nil, let chapter = p.chapter, !chapter.isEmpty {
                    Text("\(chapter), continued")
                        .font(.system(size: size * 0.75, design: .serif).italic())
                        .foregroundColor(Color(hex: 0x8C7B62))
                        .frame(maxWidth: .infinity)
                }
                ForEach(Array(p.blocks.enumerated()), id: \.offset) { _, b in
                    if let h = b.h {
                        Text(h.uppercased())
                            .font(.system(size: size * 0.85, weight: .bold, design: .serif))
                            .kerning(1.2)
                            .foregroundColor(Self.rust)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, size * 0.5)
                    } else if let para = b.p {
                        Text(para)
                            .font(.system(size: size, design: .serif))
                            .italic(para.contains("\n"))
                            .lineSpacing(size * 0.45)
                            .foregroundColor(Self.ink)
                            .padding(.leading, para.contains("\n") ? size : 0)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }
        } else {
            Text("Opening the book...")
                .font(.system(size: 15, design: .serif).italic())
                .foregroundColor(Color(hex: 0x8C7B62))
                .frame(maxWidth: .infinity)
        }
    }

    private func end(id: Int, n: Int, total: Int?, alreadyRead: Bool) -> some View {
        VStack(spacing: 12) {
            Rectangle().fill(Color(hex: 0xC9B994)).frame(height: 2).padding(.vertical, 14)
            if let done {
                VStack(spacing: 8) {
                    PixelSprite(art: PixelSprites.flame, scale: 5)
                    Text(done.finished ? "You finished \(club.book(id)?.title ?? "the book")!" : "Part \(done.part) done")
                        .font(.system(size: 21, weight: .bold, design: .serif))
                        .foregroundColor(Pixel.gold)
                        .multilineTextAlignment(.center)
                    Text(done.streak == 1 ? "1 day streak. Come back tomorrow for day 2." : "\(done.streak) day streak. See you tomorrow.")
                        .font(Pixel.mono(12)).foregroundColor(Pixel.cream)
                    SendButton(title: "SEND TO CHAT",
                               payload: ScorePayload(game: .books, score: done.part, day: Daily.number(),
                                                     marks: [String(done.streak)], title: club.book(id)?.title),
                               session: session, status: $status)
                    if !done.finished {
                        PixelActionButton(title: "KEEP READING", palette: Pixel.row, scale: 2) { openPart(id, done.part + 1) }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .pixelBox(Pixel.panel, step: 3)
            } else {
                PixelActionButton(title: alreadyRead ? "✓ READ · MARK AGAIN" : "I READ PART \(n)", scale: 2) { markRead(id, n) }
                    .burstOnTap(.books)
                    .disabled(club.busy)
                Text("Finishing one part a day keeps your streak.")
                    .font(Pixel.mono(11)).foregroundColor(Color(hex: 0x8C7B62))
                if let error { Text(error).font(Pixel.mono(11)).foregroundColor(Color(hex: 0xB23A3A)) }
            }
            HStack {
                Button { openPart(id, n - 1) } label: { Text("◀ Part \(n - 1)").font(Pixel.mono(12, .bold)) }
                    .disabled(n <= 1).opacity(n <= 1 ? 0.3 : 1)
                Spacer()
                Button { openPart(id, n + 1) } label: { Text("Part \(n + 1) ▶").font(Pixel.mono(12, .bold)) }
                    .disabled(total.map { n >= $0 } ?? false).opacity(total.map { n >= $0 } ?? false ? 0.3 : 1)
            }
            .buttonStyle(.plain)
            .foregroundColor(Color(hex: 0x6B5B45))
            .padding(.top, 8)
        }
    }

    // MARK: Actions

    private func openPart(_ id: Int, _ n: Int) {
        done = nil
        error = nil
        status = .idle
        screen = .read(id, n)
    }

    private func commit(_ book: Book) {
        error = nil
        Task { @MainActor in
            do {
                try await club.commit(book.id)
                openPart(book.id, club.nextPart(book.id))
            } catch {
                self.error = (error as? BookAPI.Failure)?.message ?? "Couldn't save. Try again."
            }
        }
    }

    private func markRead(_ id: Int, _ n: Int) {
        error = nil
        Task { @MainActor in
            do {
                let streak = try await club.markRead(book: id, part: n)
                done = Done(part: n, streak: streak, finished: club.part.map { n >= $0.parts } ?? false)
            } catch {
                self.error = (error as? BookAPI.Failure)?.message ?? "Couldn't save. Try again."
            }
        }
    }
}

/// A book cover: its color, title and author, set like an old paperback.
struct BookCover: View {
    let book: Book
    var small = false

    var body: some View {
        let base = Color(hex: book.colorHex)
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [base.opacity(0.75), base], startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Color.white)
            Rectangle().fill(Color.black.opacity(0.25)).frame(width: small ? 4 : 6).frame(maxHeight: .infinity, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(Color(hex: 0xFFF8EA).opacity(0.35)).frame(height: small ? 3 : 4)
                .frame(maxHeight: .infinity, alignment: .top).padding(.top, small ? 16 : 26).padding(.leading, small ? 6 : 8)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.system(size: small ? 11 : 13, weight: .bold, design: .serif))
                    .foregroundColor(Color(hex: 0xFFF8EA))
                    .lineLimit(4)
                    .minimumScaleFactor(0.7)
                Text(book.author)
                    .font(Pixel.mono(small ? 7 : 8))
                    .foregroundColor(Color(hex: 0xFFF8EA).opacity(0.85))
                    .lineLimit(2)
            }
            .padding(.horizontal, small ? 7 : 9)
            .padding(.bottom, small ? 7 : 9)
        }
        .aspectRatio(2 / 3, contentMode: .fit)
        .overlay(Rectangle().stroke(Pixel.edge, lineWidth: Look.sleek ? 0 : 2))
        .background(Pixel.dropShadow.offset(x: 3, y: 3))
        .shadow(color: .black.opacity(Look.sleek ? 0.14 : 0), radius: 6, y: 3)
    }
}
