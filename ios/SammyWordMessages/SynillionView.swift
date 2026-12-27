import SwiftUI

/// Synillion: three words a set, name a synonym for each. The first set is
/// today's (it counts for the streak); "dive 3 more" goes four sets deeper.
/// Mirrors src/Synillion.jsx.
struct SynillionView: View {
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    @StateObject private var game = SynillionGame()
    @State private var showNote = false
    @State private var status: SendStatus = .idle

    var body: some View {
        VStack(spacing: 0) {
            GameHeader(game: .synillion, onHome: onHome) {
                Button { showNote.toggle() } label: {
                    PixelStat(label: "TODAY ⓘ", value: "\(game.today)/100")
                }
                .buttonStyle(.plain)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let friend = incoming, !session.incomingIsMine { FriendBanner(friend: friend) }
                    Text("Name a synonym for each word. The rarer it is, the more it scores: up to 100.")
                        .font(Pixel.mono(14))
                        .foregroundColor(Pixel.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if showNote {
                        Text(((game.puzzle?.note).map { $0 + "\n\n" } ?? "") + "Points: the Synillion 💎 100, ultra rare 85, rare 60, common 30, easy 10. Today's score is your first three words, averaged. Bonus sets don't change it.")
                            .font(Pixel.mono(13))
                            .foregroundColor(Pixel.cream)
                            .padding(.leading, 10)
                            .overlay(Rectangle().fill(Pixel.gold).frame(width: 2), alignment: .leading)
                    }
                    if let problem = game.problem {
                        Text(problem).font(Pixel.mono(13, .bold)).foregroundColor(Color(hex: 0xF07A84))
                        PixelActionButton(title: "PLAY ON SAMAREI.COM") { session.openURL(Synillion.site) }
                        PixelActionButton(title: "TRY AGAIN", palette: Pixel.row) { Task { await game.load() } }
                    } else if let puzzle = game.puzzle {
                        content(puzzle)
                    } else {
                        Text("Fetching today's words…").font(Pixel.mono(13)).foregroundColor(Pixel.muted)
                    }
                }
                .padding(18)
            }
        }
        .task { await game.load() }
    }

    @ViewBuilder
    private func content(_ puzzle: Synillion.Puzzle) -> some View {
        HStack {
            PixelText(game.round == 0 ? "TODAY'S THREE" : "BONUS SET \(game.round)", scale: 1.5, color: Pixel.gold, shadow: nil)
            Spacer()
            PixelText("SET \(game.round + 1) OF \(puzzle.rounds.count)", scale: 1.5, color: Pixel.gold, shadow: nil)
        }
        ForEach(Array(puzzle.rounds[game.round].enumerated()), id: \.offset) { slot, word in
            SynillionCard(day: puzzle.day, round: game.round, slot: slot, word: word,
                          result: game.results[slot]) { game.finish(slot: slot, $0) }
                .id("\(puzzle.day)-\(game.round)-\(slot)")
        }
        if game.setDone { setSummary(puzzle) }
        if game.round > 0 {
            Button("← back to set \(game.round)") { game.round -= 1 }
                .font(Pixel.mono(13))
                .foregroundColor(Pixel.muted)
        }
    }

    @ViewBuilder
    private func setSummary(_ puzzle: Synillion.Puzzle) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(game.setPoints)/100").font(Pixel.mono(22, .bold)).foregroundColor(Pixel.cream)
                Text(game.round == 0 ? "today" : "this set").font(Pixel.mono(14)).foregroundColor(Pixel.muted)
                Spacer()
                Text(game.results.map(Synillion.mark).joined()).font(.system(size: 20))
            }
            if let words = game.reveals[game.round] {
                ForEach(Array(words.enumerated()), id: \.offset) { i, rv in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(rv.word).font(Pixel.mono(17, .bold)).foregroundColor(Pixel.cream)
                            Spacer()
                            Text(game.results[i]?.guess.map { "\($0) · \(Synillion.points(game.results[i]))" } ?? "no answer · 0")
                                .font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                        }
                        Text(rarest(rv)).font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text("Finding the rarest answers…").font(Pixel.mono(12)).foregroundColor(Pixel.muted)
            }
            if game.round + 1 < puzzle.rounds.count {
                PixelActionButton(title: "DIVE 3 MORE ↓", palette: Pixel.row) { game.dive() }
            } else {
                Text("That's every word today. New ones at midnight Pacific.")
                    .font(Pixel.mono(12)).foregroundColor(Pixel.muted)
            }
            if game.todayDone {
                SendButton(title: "SEND TO CHAT", payload: game.payload, session: session, status: $status,
                           onSend: { DailyStore.record(game.payload) })
                ShareLink(item: Synillion.shareText(day: puzzle.day, game.saved)) {
                    Text("Share your score").font(Pixel.mono(13, .bold)).foregroundColor(Pixel.gold)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 6)
    }

    private func rarest(_ rv: Synillion.RevealWord) -> AttributedString {
        var out = AttributedString("rarest: ")
        for (k, a) in rv.answers.prefix(5).enumerated() {
            if k > 0 { out += AttributedString(", ") }
            var word = AttributedString(a.text + (a.gem ? " 💎" : ""))
            if a.gem { word.foregroundColor = Pixel.gold; word.font = Pixel.mono(12, .bold) }
            out += word
            out += AttributedString(" \(Synillion.tier(gem: a.gem, depth: a.depth).points)")
        }
        return out
    }
}

/// One word: the clue, a guess field, and once answered, the depth it scored.
private struct SynillionCard: View {
    let day: String
    let round: Int
    let slot: Int
    let word: Synillion.Word
    let result: Synillion.Result?
    let onDone: (Synillion.Result) -> Void

    @State private var guess = ""
    @State private var misses: [String] = []
    @State private var note: String?
    @State private var busy = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.word).font(Pixel.mono(20, .bold)).foregroundColor(Pixel.cream)
                Text(word.clue).font(Pixel.mono(13).italic()).foregroundColor(Pixel.muted).lineLimit(2)
                Spacer(minLength: 4)
                Text("\(word.total) answers").font(Pixel.mono(11)).foregroundColor(Pixel.muted)
            }
            if let result {
                HStack(alignment: .firstTextBaseline) {
                    if let g = result.guess {
                        Text(g + (result.gem ? " 💎" : ""))
                            .font(Pixel.mono(18, .bold))
                            .foregroundColor(result.gem || result.depth >= 3000 ? Pixel.gold : Pixel.green)
                    } else {
                        Text("no answer" + (result.misses.isEmpty ? "" : " · tried \(result.misses.joined(separator: ", "))"))
                            .font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                    }
                    Spacer()
                    Text("\(Synillion.mark(result)) \(result.guess == nil ? "no answer" : Synillion.tier(gem: result.gem, depth: result.depth).label) · +\(Synillion.points(result))")
                        .font(Pixel.mono(13)).foregroundColor(Pixel.cream)
                }
            } else {
                HStack(spacing: 8) {
                    TextField("", text: $guess, prompt: Text("a synonym…").foregroundColor(Pixel.muted.opacity(0.6)))
                        .font(Pixel.mono(16, .bold))
                        .foregroundColor(Pixel.cream)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($typing)
                        .onSubmit { Task { await submit() } }
                        .onChange(of: guess) { _ in note = nil }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .pixelBox(Pixel.row, step: 2)
                    Button { Task { await submit() } } label: {
                        PixelText(busy ? "…" : "DIVE", scale: 2).padding(.horizontal, 10).padding(.vertical, 8)
                    }
                    .buttonStyle(PixelButtonStyle(step: 2))
                    .disabled(busy)
                }
                HStack {
                    Text(note ?? (misses.isEmpty ? "" : "missed: \(misses.joined(separator: ", "))"))
                        .font(Pixel.mono(11)).foregroundColor(Pixel.muted)
                    Spacer()
                    Button("skip") { onDone(.init(guess: nil, depth: 0, gem: false, misses: misses)) }
                        .font(Pixel.mono(11)).foregroundColor(Pixel.muted)
                }
            }
        }
        .padding(14)
        .pixelBox(Pixel.row, step: 3)
        // The rarer the answer, the bigger the burst.
        .burst(.synillion, when: result?.guess != nil,
               count: result.map { $0.gem ? 8 : $0.depth >= 3000 ? 7 : $0.depth >= 800 ? 6 : 4 } ?? 4)
    }

    private func submit() async {
        let g = Synillion.normalize(guess)
        guard !g.isEmpty, !busy, result == nil else { return }
        if g == Synillion.normalize(word.word) { note = "that's the word itself, dig deeper"; return }
        if misses.contains(g) { note = "you tried that one"; return }

        // Listed answers: checked right here.
        for form in Synillion.variants(g) {
            let h = Synillion.hash(day: day, round: round, slot: slot, form)
            if let hit = word.answers.first(where: { $0.h == h }) {
                Haptics.wordScored(length: g.count)
                onDone(.init(guess: g, depth: hit.d, gem: hit.g != nil, misses: misses))
                return
            }
        }

        busy = true
        note = "not on our list, asking the judge…"
        let verdict = await Synillion.judge(round: round, slot: slot, guess: g)
        busy = false
        switch verdict {
        case .yes(let depth):
            Haptics.wordScored(length: g.count)
            onDone(.init(guess: g, depth: depth, gem: false, misses: misses))
        case .outOfJudging:
            note = "the judge is done for today. Try another word"
        case .no:
            let next = misses + [g]
            guess = ""
            if next.count >= Synillion.tries {
                note = nil
                onDone(.init(guess: nil, depth: 0, gem: false, misses: next))
            } else {
                misses = next
                let left = Synillion.tries - next.count
                note = "not a synonym here. \(left) \(left == 1 ? "try" : "tries") left"
                typing = true
            }
        }
    }
}
