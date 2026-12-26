import CoreLocation
import SwiftUI

/// Random Cafe: chance picks a cafe near you; you pick the day, the time and
/// where to meet, then send the plan to the chat. A friend's plan opens as an
/// invite with "I'm in". Mirrors src/Cafe.jsx.
struct RandomCafeView: View {
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    @State private var ownPlan = false

    var body: some View {
        VStack(spacing: 0) {
            GameHeader(game: .randomCafe, onHome: onHome) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let friend = incoming, let plan = friend.meetup, !session.incomingIsMine, !ownPlan {
                        CafeInvite(friend: friend, plan: plan, session: session) { ownPlan = true }
                    } else {
                        CafePlanner(session: session)
                    }
                }
                .padding(18)
            }
        }
    }
}

private struct CafePlanner: View {
    @ObservedObject var session: GameSession

    enum Phase { case ask, loading, spinning, plan }
    @State private var phase: Phase = .ask
    @State private var problem: String?
    @State private var place = ""
    @State private var found: RandomCafe.Found?
    @State private var cafe: RandomCafe.Cafe?
    @State private var reel = ""
    @State private var shown = Set<String>()
    @State private var day = 0
    @State private var time = RandomCafe.defaultTime()
    @State private var spot = ""
    @State private var status: SendStatus = .idle
    @StateObject private var locator = CafeLocator()

    private let days = RandomCafe.dayChoices()

    var body: some View {
        switch phase {
        case .ask, .loading: ask
        case .spinning: spinner
        case .plan: plan
        }
    }

    // MARK: Ask

    private var ask: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Let chance pick the coffee spot. Then choose when and where to meet, and send it to the chat.")
                .font(Pixel.mono(14))
                .foregroundColor(Pixel.cream)
                .fixedSize(horizontal: false, vertical: true)
            Text("Random Cafe uses your location to find cafes near you. It's rounded to about 100 m and never stored.")
                .font(Pixel.mono(12))
                .foregroundColor(Pixel.muted)
                .fixedSize(horizontal: false, vertical: true)
            PixelActionButton(title: phase == .loading ? "FINDING CAFES…" : "USE MY LOCATION") {
                find {
                    let here = try await locator.locate()
                    return try await RandomCafe.near(here)
                }
            }
            .disabled(phase == .loading)
            HStack(spacing: 8) {
                TextField("", text: $place, prompt: Text("or type a neighborhood, city…").foregroundColor(Pixel.muted.opacity(0.7)))
                    .font(Pixel.mono(15, .bold))
                    .foregroundColor(Pixel.cream)
                    .submitLabel(.search)
                    .onSubmit(searchPlace)
                    .padding(.horizontal, 10).padding(.vertical, 9)
                    .pixelBox(Pixel.row, step: 2)
                Button(action: searchPlace) {
                    PixelText("SEARCH", scale: 1.5).padding(.horizontal, 8).padding(.vertical, 9)
                }
                .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2))
                .disabled(place.trimmingCharacters(in: .whitespaces).isEmpty || phase == .loading)
            }
            if let problem {
                Text(problem)
                    .font(Pixel.mono(13, .bold))
                    .foregroundColor(Color(hex: 0xF07A84))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func searchPlace() {
        let q = place.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        find { try await RandomCafe.near(place: q) }
    }

    private func find(_ load: @escaping () async throws -> RandomCafe.Found) {
        problem = nil
        phase = .loading
        Task { @MainActor in
            do {
                let res = try await load()
                found = res
                await spin(res.cafes)
            } catch RandomCafe.Failure.message(let m) {
                problem = m
                phase = .ask
            } catch let e as CafeLocator.Problem {
                problem = e.errorDescription
                phase = .ask
            } catch {
                problem = "Couldn't load cafes right now. Check your connection."
                phase = .ask
            }
        }
    }

    // MARK: Spin

    private var spinner: some View {
        Text(reel)
            .font(Pixel.mono(20, .bold))
            .foregroundColor(Pixel.gold)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .frame(maxWidth: .infinity, minHeight: 130)
            .padding(.horizontal, 10)
            .pixelBox(Pixel.featured, step: 3)
    }

    @MainActor
    private func spin(_ cafes: [RandomCafe.Cafe]) async {
        guard let choice = RandomCafe.pick(cafes, shown: shown) else { return }
        shown.insert(choice.id)
        if cafes.count > 1 && !reduceMotion {
            phase = .spinning
            for i in 0..<14 {
                reel = cafes.randomElement()?.name ?? ""
                try? await Task.sleep(nanoseconds: UInt64((45 + Double(i * i) * 2.2) * 1_000_000))
            }
        }
        cafe = choice
        status = .idle
        Haptics.wordScored(length: 6)
        phase = .plan
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: Plan

    private var when: Date { RandomCafe.combine(day: days[day].date, time: time) }
    private var meetSpot: String { String(spot.trimmingCharacters(in: .whitespaces).prefix(60)) }

    private var payload: ScorePayload? {
        guard let cafe else { return nil }
        return ScorePayload(game: .randomCafe, score: nil,
                            meetup: Meetup(cafe: cafe.name, address: cafe.address, lat: cafe.lat, lng: cafe.lng,
                                           time: when, spot: meetSpot))
    }

    @ViewBuilder private var plan: some View {
        if let cafe, let found {
            VStack(alignment: .leading, spacing: 8) {
                PixelText("YOUR RANDOM CAFE", scale: 1.5, color: Pixel.gold, shadow: nil)
                Text(cafe.name)
                    .font(Pixel.mono(22, .bold))
                    .foregroundColor(Pixel.cream)
                    .fixedSize(horizontal: false, vertical: true)
                Text([cafe.address, cafe.distText].filter { !$0.isEmpty }.joined(separator: " · ")
                     + (found.center.label.map { " from \($0)" } ?? ""))
                    .font(Pixel.mono(12))
                    .foregroundColor(Pixel.muted)
                if !cafe.hours.isEmpty {
                    Text("Hours: \(cafe.hours)").font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                }
                HStack(spacing: 10) {
                    PixelActionButton(title: "OPEN IN MAPS", palette: Pixel.row, scale: 1.5) {
                        if let url = payload?.meetup?.mapsURL { session.openURL(url) }
                    }
                    PixelActionButton(title: "↻ REROLL", palette: Pixel.row, scale: 1.5) {
                        Task { await spin(found.cafes) }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(Pixel.featured, step: 3)

            PixelText("WHEN", scale: 1.5, color: Pixel.gold, shadow: nil)
            chips(days.indices.map { days[$0].label }, selected: days[day].label) { label in
                day = days.firstIndex { $0.label == label } ?? 0
            }
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .font(Pixel.mono(14, .bold))
                .foregroundColor(Pixel.cream)
                .tint(Pixel.gold)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .pixelBox(Pixel.row, step: 2)

            PixelText("WHERE TO MEET (OPTIONAL)", scale: 1.5, color: Pixel.gold, shadow: nil)
            TextField("", text: $spot, prompt: Text("e.g. out front, by the big window").foregroundColor(Pixel.muted.opacity(0.7)))
                .font(Pixel.mono(15, .bold))
                .foregroundColor(Pixel.cream)
                .submitLabel(.done)
                .padding(.horizontal, 10).padding(.vertical, 9)
                .pixelBox(Pixel.row, step: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(payload?.meetup?.whenText ?? "").font(Pixel.mono(16, .bold)).foregroundColor(Pixel.gold)
                if !meetSpot.isEmpty {
                    Text("Meet: \(meetSpot)").font(Pixel.mono(13)).foregroundColor(Pixel.cream)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(Pixel.row, step: 2)

            if let payload {
                PulseSendButton(title: "SEND THE INVITE", payload: payload, session: session, status: $status)
            }
        }
    }

    private func chips(_ items: [String], selected: String, pick: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                Button { pick(item) } label: {
                    Text(item)
                        .font(Pixel.mono(12, .bold))
                        .foregroundColor(Pixel.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(PixelButtonStyle(palette: item == selected ? Pixel.featured : Pixel.row, step: 2))
                .accessibilityAddTraits(item == selected ? .isSelected : [])
            }
        }
    }
}

/// A friend's plan: where, when, where to meet, and "I'm in".
private struct CafeInvite: View {
    let friend: ScorePayload
    let plan: Meetup
    @ObservedObject var session: GameSession
    let onOwn: () -> Void
    @State private var status: SendStatus = .idle

    private var reply: ScorePayload {
        var going = plan
        going.going = true
        return ScorePayload(game: .randomCafe, score: nil, meetup: going)
    }

    private var past: Bool { plan.time < Date().addingTimeInterval(-2 * 3600) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(plan.going ? "\(friend.senderName ?? "Your friend") is in ☕"
                            : "\(friend.senderName ?? "A friend") picked a random cafe.")
                .font(Pixel.mono(14))
                .foregroundColor(Pixel.cream)
            VStack(alignment: .leading, spacing: 8) {
                PixelText("THE PLAN", scale: 1.5, color: Pixel.gold, shadow: nil)
                Text(plan.cafe).font(Pixel.mono(22, .bold)).foregroundColor(Pixel.cream)
                    .fixedSize(horizontal: false, vertical: true)
                if !plan.address.isEmpty {
                    Text(plan.address).font(Pixel.mono(12)).foregroundColor(Pixel.muted)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.whenText).font(Pixel.mono(16, .bold)).foregroundColor(Pixel.gold)
                    if !plan.spot.isEmpty {
                        Text("Meet: \(plan.spot)").font(Pixel.mono(13)).foregroundColor(Pixel.cream)
                    }
                }
                if past { Text("This one already happened.").font(Pixel.mono(12)).foregroundColor(Pixel.muted) }
                PixelActionButton(title: "OPEN IN MAPS", palette: Pixel.row, scale: 1.5) {
                    if let url = plan.mapsURL { session.openURL(url) }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(Pixel.featured, step: 3)

            if !past && !plan.going {
                SendButton(title: "I'M IN", payload: reply, session: session, status: $status)
            }
            PixelActionButton(title: "PICK MY OWN RANDOM CAFE", palette: Pixel.row, scale: 1.5, action: onOwn)
        }
    }
}

/// Random Cafe's send: a filled button that breathes slowly (bigger, with a
/// soft ring) until it's tapped, then a haptic tap and the bubble goes out.
/// Holds still with Reduce Motion on. Mirrors `.cafe-send` in src/cafe.css.
private struct PulseSendButton: View {
    let title: String
    let payload: ScorePayload
    @ObservedObject var session: GameSession
    @Binding var status: SendStatus
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fill: Color { Look.sleek ? Color(hex: 0x36A3A0) : Color(hex: 0x3FBF6F) }
    private var done: Bool { status == .sent || status == .sending }

    var body: some View {
        VStack(spacing: 8) {
            Button {
                Haptics.send()
                Delivery.send(payload, session: session, status: $status)
            } label: {
                Text(status == .sent ? "SENT ✓" : status == .sending ? "SENDING…" : title)
                    .font(Look.sleek ? .system(size: 17, weight: .semibold) : Pixel.mono(18, .bold))
                    .foregroundColor(Look.sleek ? .white : Color(hex: 0x0A0818))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background {
                        if Look.sleek {
                            RoundedRectangle(cornerRadius: 8).fill(Clean.gradient)
                        } else {
                            Rectangle().fill(fill).overlay(Rectangle().strokeBorder(Color(hex: 0x0A0818), lineWidth: 4))
                        }
                    }
                    .background {
                        // The soft ring that swells and fades with each breath.
                        RoundedRectangle(cornerRadius: Look.sleek ? 12 : 2)
                            .fill(fill.opacity(breathe && !done ? 0 : 0.35))
                            .padding(breathe && !done ? -9 : 0)
                    }
            }
            .buttonStyle(PressScale())
            .scaleEffect(breathe && !done ? 1.025 : 1)
            .disabled(done)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { breathe = true }
            }
            if status == .staged {
                Text("It's waiting in the text field. Tap the send arrow.")
                    .font(Pixel.mono(12))
                    .foregroundColor(Pixel.muted)
            }
        }
        .padding(.top, 4)
    }
}

/// Squishes a little while pressed.
private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
