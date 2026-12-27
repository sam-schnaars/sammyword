import CoreLocation
import MapKit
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
    @State private var reel: RandomCafe.Cafe?   // the cafe the spin is passing over
    @State private var here: CLLocationCoordinate2D?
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
                    let me = try await locator.locate()
                    here = me
                    return try await RandomCafe.near(me)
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
        here = nil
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

    private var spinner: some View { map }

    /// The map stays on screen through the spin and the plan, so it never
    /// reloads: it glides after the spin, then settles on the pick.
    @ViewBuilder private var map: some View {
        if let found {
            ZStack(alignment: .bottom) {
                CafeMapView(cafes: found.cafes, center: found.center, focus: reel,
                            picked: phase == .spinning ? nil : cafe, here: here)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: Look.sleek ? 26 : 0, style: .continuous))
                    .shadow(color: Color(hex: 0x14102E).opacity(0.12), radius: 15, y: 8)
                    // Coffee pops out of the pin when the spin lands.
                    .burst(.randomCafe, when: phase == .plan && cafe != nil, count: 6)
                if phase == .spinning, let reel {
                    HStack(spacing: 6) {
                        Text("picking…").font(.system(size: 13)).foregroundColor(.secondary)
                        Text(reel.name).font(.system(size: 18, design: .serif)).foregroundColor(.black).lineLimit(1)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(12)
                    .transition(.opacity)
                }
            }
        }
    }

    @MainActor
    private func spin(_ cafes: [RandomCafe.Cafe]) async {
        guard let choice = RandomCafe.pick(cafes, shown: shown) else { return }
        shown.insert(choice.id)
        if cafes.count > 1 && !reduceMotion {
            phase = .spinning
            cafe = nil
            var last: RandomCafe.Cafe?
            for i in 1...12 {
                // Hop to a different cafe each step, slowing down like a wheel.
                var next = cafes.randomElement()
                while next == last, cafes.count > 1 { next = cafes.randomElement() }
                last = next
                reel = next
                Haptics.tick()
                try? await Task.sleep(nanoseconds: UInt64((90 + Double(i * i) * 3) * 1_000_000))
            }
            reel = nil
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
            map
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
            CafeTimePicker(time: $time)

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
                            RoundedRectangle(cornerRadius: 999).fill(Clean.gradient)
                        } else {
                            Rectangle().fill(fill).overlay(Rectangle().strokeBorder(Color(hex: 0x0A0818), lineWidth: 4))
                        }
                    }
                    .background {
                        // The soft ring that swells and fades with each breath.
                        RoundedRectangle(cornerRadius: Look.sleek ? 999 : 2, style: .continuous)
                            .fill(fill.opacity(breathe && !done ? 0 : 0.35))
                            .padding(breathe && !done ? -9 : 0)
                    }
            }
            .buttonStyle(PressScale())
            .scaleEffect(breathe && !done ? 1.025 : 1)
            .disabled(done)
            .burst(.randomCafe, when: status == .staged || status == .sent, count: 7)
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

// MARK: - Map

/// Random Cafe's map: Apple Maps without its own points of interest, every
/// nearby cafe as a soft dot, you as a blue dot, and the pick as a gradient
/// pin. Mirrors src/CafeMap.jsx. iOS 17 gets the camera glide and a tilted
/// 3D landing; iOS 16 shows the same pins on the classic map.
struct CafeMapView: View {
    let cafes: [RandomCafe.Cafe]
    let center: RandomCafe.Center
    let focus: RandomCafe.Cafe?
    let picked: RandomCafe.Cafe?
    let here: CLLocationCoordinate2D?

    var body: some View {
        if #available(iOS 17.0, *) {
            ModernCafeMap(cafes: cafes, focus: focus, picked: picked, here: here)
        } else {
            LegacyCafeMap(cafes: cafes, center: center, focus: focus, picked: picked)
        }
    }
}

extension RandomCafe.Cafe {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

/// One cafe on the map: a dot, a bigger teal dot while the spin passes over
/// it, or the gradient pin with its name once picked.
private struct CafeMarker: View {
    enum Kind { case dot, hop, pick }
    let kind: Kind
    let name: String
    @State private var pulse = false

    var body: some View {
        switch kind {
        case .dot:
            Circle().fill(Color(hex: 0x9B8CF2)).frame(width: 12, height: 12)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        case .hop:
            Circle().fill(Color(hex: 0x36A3A0)).frame(width: 18, height: 18)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .background(Circle().fill(Color(hex: 0x36A3A0).opacity(0.25)).frame(width: 32, height: 32))
        case .pick:
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(Color(hex: 0x36A3A0).opacity(pulse ? 0 : 0.45))
                        .frame(width: pulse ? 80 : 24, height: pulse ? 80 : 24)
                        .offset(y: 22)
                    Text("☕").font(.system(size: 20))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Clean.gradient))
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                        .shadow(color: Color(hex: 0x14102E).opacity(0.35), radius: 9, y: 6)
                }
                Text(name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.black)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(.white))
                    .shadow(color: Color(hex: 0x14102E).opacity(0.18), radius: 5, y: 2)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { pulse = true }
            }
        }
    }
}

private func markerKind(_ c: RandomCafe.Cafe, focus: RandomCafe.Cafe?, picked: RandomCafe.Cafe?) -> CafeMarker.Kind {
    if let picked { return c.id == picked.id ? .pick : .dot }
    return c.id == focus?.id ? .hop : .dot
}

@available(iOS 17.0, *)
private struct ModernCafeMap: View {
    let cafes: [RandomCafe.Cafe]
    let focus: RandomCafe.Cafe?
    let picked: RandomCafe.Cafe?
    let here: CLLocationCoordinate2D?
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom, .pitch]) {
            if let here {
                Annotation("You", coordinate: here) {
                    Circle().fill(Color(hex: 0x2F7BF6)).frame(width: 16, height: 16)
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                        .background(Circle().fill(Color(hex: 0x2F7BF6).opacity(0.2)).frame(width: 30, height: 30))
                }
                .annotationTitles(.hidden)
            }
            ForEach(cafes) { c in
                Annotation(c.name, coordinate: c.coordinate, anchor: c.id == picked?.id ? .bottom : .center) {
                    CafeMarker(kind: markerKind(c, focus: focus, picked: picked), name: c.name)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .mapControls { MapCompass() }
        .onChange(of: focus?.id) { _, _ in
            guard picked == nil, let f = focus else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                camera = .camera(MapCamera(centerCoordinate: f.coordinate, distance: 2600))
            }
        }
        .onChange(of: picked?.id) { _, _ in
            guard let p = picked else { return }
            withAnimation(.easeInOut(duration: 0.9)) {
                camera = .camera(MapCamera(centerCoordinate: p.coordinate, distance: 900, heading: 0, pitch: 50))
            }
        }
        .onAppear {
            if let p = picked { camera = .camera(MapCamera(centerCoordinate: p.coordinate, distance: 900, heading: 0, pitch: 50)) }
        }
    }
}

private struct LegacyCafeMap: View {
    let cafes: [RandomCafe.Cafe]
    let center: RandomCafe.Center
    let focus: RandomCafe.Cafe?
    let picked: RandomCafe.Cafe?
    @State private var region: MKCoordinateRegion

    init(cafes: [RandomCafe.Cafe], center: RandomCafe.Center, focus: RandomCafe.Cafe?, picked: RandomCafe.Cafe?) {
        self.cafes = cafes
        self.center = center
        self.focus = focus
        self.picked = picked
        _region = State(initialValue: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: center.lat, longitude: center.lng),
            span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)))
    }

    var body: some View {
        Map(coordinateRegion: $region, annotationItems: cafes) { c in
            MapAnnotation(coordinate: c.coordinate) {
                CafeMarker(kind: markerKind(c, focus: focus, picked: picked), name: c.name)
            }
        }
        .onChange(of: focus?.id) { _ in
            guard picked == nil, let f = focus else { return }
            withAnimation(.easeInOut(duration: 0.18)) { region.center = f.coordinate }
        }
        .onChange(of: picked?.id) { _ in
            guard let p = picked else { return }
            withAnimation(.easeInOut(duration: 0.6)) {
                region = MKCoordinateRegion(center: p.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008))
            }
        }
    }
}

// MARK: - Time

/// Random Cafe's time picker: the time big, ‹ › to move it 15 minutes, quick
/// picks for the usual coffee hours, and a tap on the time to dial in any
/// time at all. Mirrors src/TimePicker.jsx.
struct CafeTimePicker: View {
    @Binding var time: Date
    @State private var exact = false

    private static let quick: [(String, Int, Int)] = [
        ("morning", 8, 30), ("brunch", 10, 30), ("lunch", 12, 30), ("afternoon", 15, 0), ("evening", 18, 30),
    ]

    private var parts: (clock: String, ampm: String) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let h = c.hour ?? 0, m = c.minute ?? 0
        return ("\(h % 12 == 0 ? 12 : h % 12):\(String(format: "%02d", m))", h < 12 ? "am" : "pm")
    }

    private func isOn(_ h: Int, _ m: Int) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return c.hour == h && c.minute == m
    }

    private func step(_ minutes: Int) {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute], from: time)
        let total = ((c.hour ?? 0) * 60 + (c.minute ?? 0) + minutes)
        let snapped = (Int((Double(total) / 15).rounded()) * 15 + 1440) % 1440
        time = cal.date(bySettingHour: snapped / 60, minute: snapped % 60, second: 0, of: time) ?? time
        Haptics.tick()
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                stepButton("chevron.left", "15 minutes earlier") { step(-15) }
                Button { withAnimation(.easeOut(duration: 0.2)) { exact.toggle() } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(parts.clock).font(.system(size: 54, weight: .regular, design: .serif)).monospacedDigit()
                        Text(parts.ampm).font(.system(size: 20, design: .serif)).foregroundColor(.secondary)
                    }
                    .foregroundColor(Look.sleek ? .black : Pixel.gold)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Time \(parts.clock) \(parts.ampm). Tap to choose any time.")
                stepButton("chevron.right", "15 minutes later") { step(15) }
            }
            if exact {
                DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxHeight: 150)
                    .clipped()
                    .transition(.opacity)
            }
            HStack(spacing: 6) {
                ForEach(Self.quick, id: \.0) { q in
                    quickButton(q.0, q.1, q.2)
                }
            }
        }
    }

    private func quickButton(_ name: String, _ h: Int, _ m: Int) -> some View {
                    Button {
                        time = Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: time) ?? time
                        Haptics.tick()
                    } label: {
                        VStack(spacing: 2) {
                            Text(name).font(.system(size: 11, weight: .medium))
                            Text("\(h % 12 == 0 ? 12 : h % 12):\(String(format: "%02d", m)) \(h < 12 ? "am" : "pm")")
                                .font(.system(size: 10)).foregroundColor(.secondary)
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 999).fill(.white))
                        .overlay(
                            RoundedRectangle(cornerRadius: 999)
                                .strokeBorder(isOn(h, m) ? AnyShapeStyle(Clean.gradient) : AnyShapeStyle(Color(hex: 0xE5E7EB)),
                                              lineWidth: isOn(h, m) ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn(h, m) ? .isSelected : [])
    }

    private func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .light))
                .foregroundColor(.black)
                .frame(width: 52, height: 52)
                .background(Circle().fill(.white))
                .overlay(Circle().strokeBorder(Color(hex: 0xE5E7EB)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
