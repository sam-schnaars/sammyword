import SwiftUI
import AVKit
import AVFoundation

/// Scroll Recall: today's 8 reels full-screen. Each plays about 8 seconds and
/// moves on by itself unless you swipe up first; there's no going back. Then
/// 5 questions, and the score goes to the chat like the other daily games.
struct ReelsView: View {
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    enum Phase { case intro, watching, quiz, over }
    @State private var phase: Phase = .intro
    @State private var index = 0
    @State private var players: [Int: AVPlayer] = [:]
    @StateObject private var narrator = Narrator()
    @State private var dragOffset: CGFloat = 0
    @State private var sliding = false
    @State private var pageHeight: CGFloat = 800
    /// Holding a finger on the reel plays it at 2×.
    @State private var fast = false
    @State private var holdTask: Task<Void, Never>?
    @State private var advanceTask: Task<Void, Never>?
    @State private var q = 0
    @State private var picked: Int?
    @State private var answers: [Bool] = []
    @State private var status: SendStatus = .idle
    /// A replay after today's set was already done: not recorded or sent.
    @State private var practice = false

    private let day = Daily.number()
    private var reelSet: Reels.ReelSet? { Reels.set(day: day) }
    private var reels: [Reel] { reelSet?.reels ?? [] }
    private var quiz: [ReelQuestion] { Reels.quiz(day: day) }
    private var playedToday: String? { DailyStore.played(.reels) }
    private var correct: Int { answers.filter { $0 }.count }

    var body: some View {
        Group {
            switch phase {
            case .intro: VStack(spacing: 0) { GameHeader(game: .reels, onHome: onHome); intro }
            case .watching: watching
            case .quiz: VStack(spacing: 0) { GameHeader(game: .reels, onHome: onHome); quizView }
            case .over: VStack(spacing: 0) { GameHeader(game: .reels, onHome: onHome); over }
            }
        }
        .onDisappear { stopAll() }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let friend = incoming { FriendBanner(friend: friend) }
                VStack(spacing: 14) {
                    PixelSprite(art: Game.reels.sprite, scale: 6)
                    PixelText("DAY \(day)", scale: 3)
                    if let title = reelSet?.title { PixelText(title, scale: 2, color: Pixel.gold) }
                    Text("\(reels.count) short reels, about \(Int(Reels.seconds)) seconds each. Swipe up to skip ahead, or wait and they move on by themselves. No going back. Then \(quiz.count) questions about what you saw.")
                        .font(Pixel.mono(13))
                        .foregroundColor(Pixel.muted)
                        .multilineTextAlignment(.center)
                    if let done = playedToday {
                        PixelText("✓ TODAY: \(done)", scale: 2, color: Pixel.green)
                    }
                    Text("Footage: NASA (public domain)")
                        .font(Pixel.mono(11))
                        .foregroundColor(Pixel.muted.opacity(0.8))
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .pixelBox(Pixel.panel, step: 4)

                PixelActionButton(title: playedToday == nil ? "▶ START SCROLLING" : "▶ WATCH AGAIN (PRACTICE)", scale: playedToday == nil ? 2.5 : 2) { start() }
                    .disabled(reels.isEmpty)
            }
            .padding(18)
        }
    }

    // MARK: Watching

    /// A vertical feed: the current reel follows your finger as you drag up,
    /// with the next one already underneath, and snaps through on release.
    private var watching: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .top) {
                Color.black
                ForEach([index, index + 1].filter { $0 < reels.count }, id: \.self) { i in
                    reelPage(i)
                        .frame(width: geo.size.width, height: h)
                        .offset(y: (i == index ? 0 : h) + dragOffset)
                }
                chrome
            }
            .clipped()
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 60, maximumDistance: 12, perform: {}, onPressingChanged: hold)
            .simultaneousGesture(DragGesture(minimumDistance: 8)
                .onChanged { v in
                    guard !sliding else { return }
                    if fast || holdTask != nil { hold(false) }
                    dragOffset = min(0, v.translation.height)
                }
                .onEnded { v in
                    guard !sliding else { return }
                    if v.translation.height < -h * 0.18 || v.predictedEndTranslation.height < -h * 0.4 {
                        slideOn(height: h)
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragOffset = 0 }
                    }
                })
            .onAppear { pageHeight = h }
            .onChange(of: h) { pageHeight = $0 }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    /// One reel: the clip, and its fact read aloud and shown at the bottom.
    private func reelPage(_ i: Int) -> some View {
        let reel = reels[i]
        return ZStack(alignment: .bottom) {
            Color.black
            if let player = players[i] {
                VideoPlayer(player: player).allowsHitTesting(false)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(reel.fact)
                    .font(Pixel.mono(17, .bold))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Video: \(reel.credit)")
                    .font(Pixel.mono(10))
                    .foregroundColor(Pixel.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0x0A0818).opacity(0.85))
            .overlay(Rectangle().stroke(Pixel.gold, lineWidth: 3))
            .padding(.horizontal, 12)
            .padding(.bottom, 64)
        }
    }

    /// Progress bars, quit and voice buttons, and the swipe hint.
    private var chrome: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(0..<reels.count, id: \.self) { i in
                    Rectangle()
                        .fill(i <= index ? Color.white : Color.white.opacity(0.25))
                        .frame(height: 4)
                }
            }
            HStack {
                Button { stopAll(); onHome() } label: {
                    Text("✕").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                        .frame(width: 38, height: 38).background(Color.black.opacity(0.5))
                }
                Spacer()
                Button { narrator.muted.toggle() } label: {
                    Text(narrator.muted ? "🔇" : "🔊").font(.system(size: 18))
                        .frame(width: 38, height: 38).background(Color.black.opacity(0.5))
                }
            }
            .padding(.top, 8)
            Spacer()
            if fast {
                PixelText("2× ▶▶", scale: 2.5, color: .white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.black.opacity(0.55))
                    .padding(.bottom, 10)
            }
            HStack(spacing: 6) {
                PixelText(fast ? "LET GO FOR 1×" : "SWIPE UP · HOLD FOR 2×", scale: 1.8, color: Color.white.opacity(0.8), shadow: nil)
                Text("↑").font(.system(size: 16, weight: .black)).foregroundColor(Color.white.opacity(0.8))
            }
            .padding(.bottom, 22)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    /// A finger held on the reel for a moment plays it at 2× until let go.
    private func hold(_ pressing: Bool) {
        holdTask?.cancel()
        holdTask = nil
        if pressing {
            holdTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, phase == .watching else { return }
                fast = true
                players[index]?.rate = 2
            }
        } else if fast {
            fast = false
            if players[index]?.rate ?? 0 > 0 { players[index]?.rate = 1 }
        }
    }

    /// Slide the current reel up and out, then move on.
    private func slideOn(height: CGFloat) {
        guard !sliding, phase == .watching else { return }
        sliding = true
        narrator.stop()
        withAnimation(.easeOut(duration: 0.28)) { dragOffset = -height }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 290_000_000)
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                advance()
                dragOffset = 0
            }
            sliding = false
        }
    }

    // MARK: Quiz

    @ViewBuilder private var quizView: some View {
        if q < quiz.count {
            let item = quiz[q]
            ScrollView {
                VStack(spacing: 14) {
                    PixelText("QUESTION \(q + 1)/\(quiz.count)", scale: 2, color: Pixel.muted, shadow: nil)
                    Text(item.q)
                        .font(Pixel.mono(18, .bold))
                        .foregroundColor(Pixel.cream)
                        .multilineTextAlignment(.center)
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .pixelBox(Pixel.panel, step: 4)
                    ForEach(item.options.indices, id: \.self) { i in choice(item, i) }
                }
                .padding(18)
            }
        }
    }

    private func choice(_ item: ReelQuestion, _ i: Int) -> some View {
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
    }

    // MARK: Over

    private var over: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScoreCard(title: practice ? "PRACTICE" : "SCROLL RECALL", value: "\(correct)/\(quiz.count)",
                          detail: answers.map { $0 ? "🟩" : "🟥" }.joined())
                if let friend = incoming, let theirs = friend.score, !practice {
                    PixelText(correct > theirs ? "YOU BEAT \(friend.senderName ?? "THEM")!"
                              : correct == theirs ? "A TIE!" : "\(friend.senderName ?? "THEY") WIN THIS ONE",
                              scale: 2, color: correct >= theirs ? Pixel.green : Pixel.gold)
                }
                if practice {
                    Text("Practice round: today's score stays \(playedToday ?? "as it was").")
                        .font(Pixel.mono(12))
                        .foregroundColor(Pixel.muted)
                } else {
                    NameField()
                    SendButton(title: "SEND TO CHAT", payload: payload, session: session, status: $status)
                }
                TodayBoard(game: .reels)
            }
            .padding(18)
        }
    }

    private var payload: ScorePayload {
        ScorePayload(game: .reels, score: correct, day: day, marks: answers.map { $0 ? "1" : "0" })
    }

    // MARK: Flow

    private func start() {
        practice = playedToday != nil
        answers = []
        q = 0
        picked = nil
        status = .idle
        index = 0
        phase = .watching
        prepare(0)
        prepare(1)
        play(0)
    }

    private func prepare(_ i: Int) {
        guard i < reels.count, players[i] == nil else { return }
        let reel = reels[i]
        let player = AVPlayer(url: reel.src)
        player.isMuted = true   // the narrator does the talking
        player.seek(to: CMTime(seconds: reel.start, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 0.5, preferredTimescale: 600))
        players[i] = player
    }

    /// Play reel `i` and read its fact aloud. It moves on `Reels.seconds`
    /// after the clip actually starts (so a slow load doesn't eat into it),
    /// and never before the fact has been read. If the clip hasn't started
    /// within 6 seconds, the countdown starts anyway.
    private func play(_ i: Int) {
        let player = players[i]
        player?.play()
        narrator.speak(reels[i].fact)
        advanceTask?.cancel()
        advanceTask = Task { @MainActor in
            var waited = 0.0
            while waited < 6, player?.timeControlStatus != .playing, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                waited += 0.2
            }
            var shown = 0.0
            while !Task.isCancelled, shown < 20, shown < Reels.seconds || narrator.speaking {
                try? await Task.sleep(nanoseconds: 200_000_000)
                shown += fast ? 0.4 : 0.2   // the clock runs at 2× while held
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
            if !Task.isCancelled, phase == .watching, index == i { slideOn(height: pageHeight) }
        }
    }

    private func advance() {
        guard phase == .watching else { return }
        fast = false
        holdTask?.cancel()
        holdTask = nil
        players[index]?.pause()
        players[index] = nil
        if index + 1 >= reels.count {
            stopAll()
            phase = .quiz
            return
        }
        index += 1
        prepare(index)
        prepare(index + 1)
        play(index)
    }

    private func pick(_ i: Int, _ item: ReelQuestion) {
        guard picked == nil else { return }
        picked = i
        let right = i == item.answer
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            answers.append(right)
            picked = nil
            if q + 1 >= quiz.count {
                phase = .over
                if !practice {
                    DailyStore.record(payload)
                    Delivery.send(payload, session: session, status: $status)
                }
            } else {
                q += 1
            }
        }
    }

    private func stopAll() {
        narrator.stop()
        advanceTask?.cancel()
        players.values.forEach { $0.pause() }
        players = [:]
    }
}

/// Reads each reel's fact aloud in a robot-ish voice (Fred where the device
/// has it, otherwise a lowered standard voice). Plays even with the silent
/// switch on, like other video feeds, and ducks nothing else.
final class Narrator: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var muted = false { didSet { if muted { stop() } } }
    @Published private(set) var speaking = false
    private let synth = AVSpeechSynthesizer()

    private static let voice: AVSpeechSynthesisVoice? = {
        let all = AVSpeechSynthesisVoice.speechVoices()
        return all.first { $0.name == "Fred" } ?? AVSpeechSynthesisVoice(language: "en-US")
    }()

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String) {
        stop()
        guard !muted else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.voice
        let isFred = Self.voice?.name == "Fred"
        u.pitchMultiplier = isFred ? 1 : 0.7
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        speaking = true
        synth.speak(u)
    }

    func stop() {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        speaking = false
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = false }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = false }
    }
}
