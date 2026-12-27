import SwiftUI

/// Space Facts: today's 8 space questions, the same for everyone. Pick an
/// answer and the fact behind it shows up; tap on once you've read it. Then
/// the score goes to the chat like the other daily games. Mirrors
/// src/SpaceFacts.jsx.
struct SpaceFactsView: View {
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    enum Phase { case intro, quiz, over }
    @State private var phase: Phase
    @State private var q = 0
    @State private var picked: Int?
    @State private var marks: String
    @State private var status: SendStatus = .idle

    private let day: Int
    private let quiz: [SpaceQuestion]

    init(incoming: ScorePayload?, session: GameSession, onHome: @escaping () -> Void) {
        self.incoming = incoming
        _session = ObservedObject(wrappedValue: session)
        self.onHome = onHome
        let day = Daily.number()
        self.day = day
        self.quiz = SpaceFacts.quiz(day: day)
        let past = SpaceFacts.savedMarks(day: day)
        _marks = State(initialValue: past ?? "")
        _phase = State(initialValue: past == nil ? .intro : .over)
    }

    private var correct: Int { marks.filter { $0 == "1" }.count }
    private var payload: ScorePayload {
        ScorePayload(game: .spaceFacts, score: correct, day: day, marks: marks.map(String.init))
    }

    var body: some View {
        VStack(spacing: 0) {
            GameHeader(game: .spaceFacts, onHome: onHome) {
                PixelStat(label: "DAY", value: "#\(day)")
            }
            ScrollView {
                VStack(spacing: 16) {
                    switch phase {
                    case .intro: intro
                    case .quiz: question
                    case .over: over
                    }
                }
                .padding(18)
            }
        }
    }

    // MARK: Intro

    private var intro: some View {
        VStack(spacing: 18) {
            if let friend = incoming, !session.incomingIsMine { FriendBanner(friend: friend) }
            VStack(spacing: 14) {
                PixelSprite(art: Game.spaceFacts.sprite, scale: 6)
                FreshLine(text: "today's set #\(day) · next set in \(SpaceFacts.untilNext())", lead: "NEW EVERY DAY")
                Text("\(quiz.count) questions about space, the same for everyone today. Every answer, right or wrong, comes with a fact worth knowing.")
                    .font(Pixel.mono(14))
                    .foregroundColor(Pixel.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .pixelBox(Pixel.panel, step: 4)
            PixelActionButton(title: "▶ START") { phase = .quiz }
                .burstOnTap(.spaceFacts)
                .disabled(quiz.isEmpty)
        }
    }

    // MARK: Quiz

    @ViewBuilder private var question: some View {
        if q < quiz.count {
            let item = quiz[q]
            HStack(spacing: 5) {
                ForEach(0..<quiz.count, id: \.self) { i in
                    Rectangle()
                        .fill(dotColor(i))
                        .frame(height: 6)
                }
            }
            Text(item.q)
                .font(Pixel.mono(18, .bold))
                .foregroundColor(Pixel.cream)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .frame(maxWidth: .infinity)
                .pixelBox(Pixel.panel, step: 4)
            ForEach(item.options.indices, id: \.self) { i in choice(item, i) }
            if let picked {
                VStack(alignment: .leading, spacing: 10) {
                    PixelText(picked == item.answer ? "RIGHT!" : "IT'S \(item.options[item.answer].uppercased())",
                              scale: 2, color: Pixel.gold)
                    Text(item.fact)
                        .font(Pixel.mono(14))
                        .foregroundColor(Pixel.cream)
                        .fixedSize(horizontal: false, vertical: true)
                    PixelActionButton(title: q + 1 < quiz.count ? "NEXT →" : "SEE MY SCORE", scale: 2) { next() }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .pixelBox(Pixel.featured, step: 3)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    private func dotColor(_ i: Int) -> Color {
        if i < marks.count {
            let m = marks[marks.index(marks.startIndex, offsetBy: i)]
            return m == "1" ? Color(hex: 0x3FBF6F) : Color(hex: 0xE5484D)
        }
        return i == q ? Pixel.gold : Pixel.muted.opacity(0.3)
    }

    private func choice(_ item: SpaceQuestion, _ i: Int) -> some View {
        let revealed = picked != nil
        let palette: PixelPalette
        if revealed && i == item.answer {
            palette = PixelPalette(fill: 0x2E9E5B, light: 0x7BE89A, dark: 0x16603A)
        } else if revealed && i == picked {
            palette = PixelPalette(fill: 0xB83A44, light: 0xF07A84, dark: 0x6E1A22)
        } else {
            palette = Pixel.row
        }
        return Button { pick(i, item) } label: {
            Text(item.options[i])
                .font(Pixel.mono(15, .bold))
                .foregroundColor(Pixel.cream)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
        }
        .buttonStyle(PixelButtonStyle(palette: palette, step: 3))
        .disabled(revealed)
        .opacity(revealed && i != item.answer && i != picked ? 0.5 : 1)
        .burst(.spaceFacts, when: revealed && i == item.answer && picked == item.answer)
    }

    private func pick(_ i: Int, _ item: SpaceQuestion) {
        guard picked == nil else { return }
        withAnimation(.easeOut(duration: 0.18)) { picked = i }
        marks += i == item.answer ? "1" : "0"
    }

    private func next() {
        if q + 1 < quiz.count {
            q += 1
            picked = nil
            return
        }
        SpaceFacts.save(marks: marks, day: day)
        DailyStore.record(payload)
        phase = .over
        Delivery.send(payload, session: session, status: $status)
    }

    // MARK: Over

    private var over: some View {
        VStack(spacing: 16) {
            ScoreCard(title: "SPACE FACTS", value: "\(correct)/\(quiz.count)",
                      detail: marks.map { $0 == "1" ? "🟩" : "🟥" }.joined())
            if let friend = incoming, let theirs = friend.score, !session.incomingIsMine {
                PixelText(correct > theirs ? "YOU BEAT \(friend.senderName ?? "THEM")!"
                          : correct == theirs ? "A TIE!" : "\(friend.senderName ?? "THEY") WIN THIS ONE",
                          scale: 2, color: correct >= theirs ? Pixel.green : Pixel.gold)
            }
            FreshLine(text: "next set in \(SpaceFacts.untilNext())", lead: "NEW QUESTIONS EVERY DAY")
            NameField()
            SendButton(title: "SEND TO CHAT", payload: payload, session: session, status: $status)
            TodayBoard(game: .spaceFacts)
            VStack(alignment: .leading, spacing: 10) {
                PixelText("TODAY'S FACTS", scale: 1.5, color: Pixel.gold, shadow: nil)
                ForEach(Array(quiz.enumerated()), id: \.offset) { _, item in
                    (Text(item.options[item.answer]).bold() + Text(" · \(item.fact)"))
                        .font(Pixel.mono(12))
                        .foregroundColor(Pixel.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The "new every day" note with the countdown to tomorrow's questions.
private struct FreshLine: View {
    let text: String
    let lead: String
    var body: some View {
        HStack(spacing: 8) {
            Text(lead)
                .font(.system(size: 10, weight: .semibold))
                .kerning(1)
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Clean.gradient))
            Text(text).font(Pixel.mono(12)).foregroundColor(Pixel.muted)
        }
    }
}
