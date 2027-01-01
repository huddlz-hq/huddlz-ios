import SwiftUI

struct AgendaView: View {
    var explore: () -> Void = {}
    @Environment(AccountStore.self) private var account
    @State private var store = AgendaStore()
    @State private var retry = UUID()
    @State private var position = ScrollPosition()
    /// How far down the page each day starts.
    @State private var starts: [AgendaDay.ID: CGFloat] = [:]
    @State private var picked: AgendaDay.ID?
    /// The day at the top of the page, for the strip to keep in view.
    @State private var passing: AgendaDay.ID?
    /// Whether someone has hopped to a day, so the page needs room below its last one.
    @State private var hasHopped = false
    @State private var stripHeight = sheetCorner
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The next huddl you have a place at gets the ticket.
    private var ticket: AgendaEntry? { store.days.first?.entries.first { $0.attendance == .confirmed } }

    var body: some View {
        NavigationStack {
            BandPage {
                BandHeader(title: "Your agenda", subtitle: account.user != nil && !store.days.isEmpty ? store.summary : "Everywhere you said you’d be.")
                    .padding(.bottom, 18)
            } pinned: {
                Group {
                    if store.days.isEmpty {
                        Color.clear.frame(height: sheetCorner)
                    } else {
                        // Always in reach, so you can hop from day to day.
                        DayStrip(days: store.days, picked: picked, passing: passing, show: show).padding(.top, 14).padding(.bottom, 10)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stripHeight = $0 }
            } content: {
                SignedInContent(title: "Sign in to see your agenda", kind: .games,
                                description: "When you RSVP to a huddl, it shows up here.") {
                    VStack(alignment: .leading, spacing: 10) { list }
                        // A short list can still bring its last day up to the top.
                        .padding(.bottom, hasHopped ? 420 : 0)
                }
            }
            .scrollPosition($position)
            // Once you scroll on by hand, that day is no longer where you are.
            .onScrollPhaseChange { _, phase, now in
                if phase == .interacting { picked = nil }
                if phase == .idle { passing = day(at: now.geometry.contentOffset.y + now.geometry.contentInsets.top) }
            }
            .onChange(of: account.user?.id) {
                (picked, hasHopped) = (nil, false)
                position.scrollTo(edge: .top)
            }
            .navigationTitle("Agenda")
            // RSVP changes anywhere in the app bump the account's attendance revision.
            .task(id: RequestID(userID: account.user?.id, retry: retry, attendanceRevision: account.attendanceRevision)) {
                await store.load(account: account)
            }
            .refreshable { await store.load(account: account) }
        }
    }

    private func day(at y: CGFloat) -> AgendaDay.ID? {
        store.days.last { starts[$0.id].map { $0 <= y + stripHeight + 60 } ?? false }?.id ?? store.days.first?.id
    }

    private func show(_ day: AgendaDay.ID) {
        (picked, hasHopped) = (day, true)
        guard let start = starts[day] else { return }
        withAnimation(HuddlStyle.spring) { position.scrollTo(y: max(0, start - (typeSize.isAccessibilitySize ? 0 : stripHeight))) }
    }

    @ViewBuilder private var list: some View {
        if store.isLoading, store.days.isEmpty {
            LoadingCards(label: "Loading your agenda…")
        } else if store.loadFailed {
            PlazaMessage(title: "Couldn’t load your agenda", message: "Check your connection and try again.") {
                Button("Try loading your agenda again") { retry = UUID() }.primaryAction()
            }
        } else if store.loadedUserID != nil, store.days.isEmpty {
            PlazaMessage(title: "Nothing on your agenda", message: "When you RSVP or join a waitlist, the huddl will appear here.", kind: .dogs) {
                Button("Explore huddlz", action: explore).primaryAction()
            }
        } else {
            if let ticket {
                NavigationLink { HuddlDetailView(id: ticket.id, listed: ticket.huddl) } label: { Ticket(huddl: ticket.huddl) }
                    .buttonStyle(CardButtonStyle())
                    .accessibilityIdentifier("agenda-\(ticket.id)")
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(BandPageSpace.content)).minY } action: { if let day = store.days.first?.id { starts[day] = $0 } }
            }
            ForEach(store.days) { day in
                let entries = day.entries.filter { $0.id != ticket?.id }
                if let first = entries.first {
                    DayHeading(name: HuddlDay.name(of: first.huddl), date: day.date)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(BandPageSpace.content)).minY } action: { if entries.count == day.entries.count { starts[day.id] = $0 } }
                    ForEach(entries) { entry in
                        NavigationLink { HuddlDetailView(id: entry.id, listed: entry.huddl) } label: {
                            HuddlCard(huddl: entry.huddl, attendance: entry.attendance, showsDate: false)
                        }
                        .buttonStyle(CardButtonStyle())
                        .accessibilityIdentifier("agenda-\(entry.id)")
                    }
                }
            }
        }
    }

    private struct RequestID: Equatable {
        let userID: String?
        let retry: UUID
        let attendanceRevision: UUID
    }
}

/// The next two weeks, or as far as your last plan. Someone stands on each day for every plan you have.
private struct DayStrip: View {
    let days: [AgendaDay]
    let picked: AgendaDay.ID?
    let passing: AgendaDay.ID?
    let show: (AgendaDay.ID) -> Void

    private struct Day: Identifiable {
        let id: String
        let letter, number: String
        let isToday: Bool
        let plans: AgendaDay?
        let spoken: String
    }

    var body: some View {
        ScrollViewReader { strip in
            row.onChange(of: passing) { _, day in
                guard let key = days.first(where: { $0.id == day })?.dateKey else { return }
                withAnimation(HuddlStyle.spring) { strip.scrollTo(key, anchor: .center) }
            }
        }
    }

    private var row: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(ahead) { day in
                    if let plans = day.plans {
                        Button { show(plans.id) } label: { face(day) }
                            .buttonStyle(CardButtonStyle())
                            .accessibilityLabel("\(day.spoken), \(plans.entries.count == 1 ? "one huddl" : "\(plans.entries.count) huddlz")\(isOnlyHoping(plans) ? ", waitlisted" : "")")
                            .accessibilityAddTraits(plans.id == picked ? .isSelected : [])
                    } else {
                        face(day).accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: picked)
    }

    /// Every plan that day is still a waitlist.
    private func isOnlyHoping(_ plans: AgendaDay) -> Bool { plans.entries.allSatisfy { $0.attendance == .waitlisted } }

    @ScaledMetric(relativeTo: .body) private var textScale = 1.0
    private var unit: CGFloat { min(1.5, max(1, textScale)) }

    private func face(_ day: Day) -> some View {
        let isPicked = day.plans != nil && day.plans?.id == picked, isHoping = day.plans.map(isOnlyHoping) ?? false
        let tile = RoundedRectangle(cornerRadius: 14)
        return VStack(spacing: 0) {
            HStack(spacing: -4) {
                ForEach(Array((day.plans?.entries.prefix(3) ?? []).enumerated()), id: \.element.id) { place, entry in
                    Passerby(isYou: place == 0, seed: entry.id).opacity(entry.attendance == .waitlisted ? 0.5 : 1)
                }
            }
            .frame(height: 38, alignment: .bottom)
            VStack(spacing: 1) {
                Text(day.letter).font(Font(Archivo.font(size: 11 * unit, weight: 700, width: 102)))
                Text(day.number).font(Font(Archivo.font(size: 19 * unit, weight: 820, width: 108)))
            }
            .foregroundStyle(isPicked ? HuddlStyle.background : day.plans == nil ? HuddlStyle.metadata : isHoping ? HuddlStyle.text : HuddlStyle.ink)
            .frame(width: 46 * unit, height: 54 * unit)
            .background(isPicked ? HuddlStyle.text : day.plans == nil || isHoping ? HuddlStyle.inset : HuddlStyle.picked, in: tile)
            .overlay {
                if day.isToday { tile.strokeBorder(HuddlStyle.text, lineWidth: 2.5) }
                else if isHoping, !isPicked { tile.strokeBorder(HuddlStyle.metadata, style: StrokeStyle(lineWidth: 2, dash: [5, 4])) }
            }
        }
        .contentShape(.rect)
    }

    private var ahead: [Day] {
        let calendar = Calendar.current, key = DateFormatter()
        key.dateFormat = "yyyy-MM-dd"
        let plans = Dictionary(days.map { ($0.dateKey, $0) }, uniquingKeysWith: { first, _ in first })
        let last = days.last?.entries.last.flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: $0.huddl.attributes.startsAt).day } ?? 0
        return (0..<min(60, max(14, last + 2))).compactMap { ahead in
            guard let date = calendar.date(byAdding: .day, value: ahead, to: .now) else { return nil }
            return Day(id: key.string(from: date), letter: date.formatted(.dateTime.weekday(.abbreviated)).uppercased(), number: date.formatted(.dateTime.day()),
                       isToday: ahead == 0, plans: plans[key.string(from: date)], spoken: date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
        }
    }
}

/// A little person standing on a date. The turquoise one is you.
private struct Passerby: View {
    let isYou: Bool
    let seed: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let pick = seed.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 997 }
        let coats: [UInt32] = [0xFF4B3E, 0x2747D9, 0xFF7AB8, 0x0F7A52, 0x7B45D6], skins: [UInt32] = [0xF3C7A6, 0xC98A5A, 0x8A5636, 0x5B3622]
        // Dark hair needs a little moonlight against the page.
        let hair = Color(hex: colorScheme == .dark ? 0x7A5443 : 0x1D1310)
        Canvas { canvas, size in
            canvas.scaleBy(x: size.width / 20, y: size.height / 36)
            canvas.stroke(Path(outline: "M7 24v11M13 24v11"), with: .color(Color(hex: 0x1F2F5C)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            canvas.fill(Path(roundedRect: CGRect(x: 2.5, y: 12, width: 15, height: 17), cornerRadius: 6.5), with: .color(isYou ? HuddlStyle.you : Color(hex: coats[pick % coats.count])))
            if isYou { canvas.fill(Path(ellipseIn: CGRect(x: 7, y: -2.5, width: 6, height: 6)), with: .color(hair)) }
            canvas.fill(Path(ellipseIn: CGRect(x: 4, y: 1, width: 12, height: 12)), with: .color(isYou ? Color(hex: 0xC98A5A) : Color(hex: skins[pick % skins.count])))
            canvas.fill(Path(outline: "M4 7q0-6.500 6-6.500 6 0 6 6.500-6-3.500-12 0z"), with: .color(hair))
        }
        .frame(width: 20, height: 36)
    }
}

/// Your ticket to what is next, with you already in the picture.
private struct Ticket: View {
    let huddl: Huddl
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            HuddlScene(huddl: huddl, isGoing: true, clear: EdgeInsets(top: 16, leading: 12, bottom: 16, trailing: 12))
                .frame(height: 216)
                .overlay(alignment: .topLeading) {
                    TimelineView(.everyMinute) { clock in
                        if huddl.isLive(at: clock.date) { LivePill() } else { TintPill(title: countdown(from: clock.date), tint: HuddlStyle.picked, fill: HuddlStyle.ink) }
                    }
                    .padding(14)
                }
            HStack(alignment: .top, spacing: 14) {
                if !typeSize.isAccessibilitySize { DateStamp(date: huddl.attributes.startsAt, timeZone: huddl.timeZone) }
                VStack(alignment: .leading, spacing: 3) {
                    if let group = huddl.hostName { Text(group).type(.tiny).foregroundStyle(HuddlStyle.metadata) }
                    Text(huddl.title).type(.section).foregroundStyle(HuddlStyle.text)
                    Text("\(huddl.startTime) \(huddl.timeZoneLabel)").type(.smallStrong).foregroundStyle(HuddlStyle.soft)
                    Text(huddl.venueLine).type(.small).foregroundStyle(HuddlStyle.metadata)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .padding(.top, 4)
        }
        .background(HuddlStyle.surface)
        .overlay {
            // Where it would tear.
            GeometryReader { ticket in
                Path { $0.move(to: CGPoint(x: 16, y: 216)); $0.addLine(to: CGPoint(x: ticket.size.width - 16, y: 216)) }
                    .stroke(HuddlStyle.background, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 9]))
            }
        }
        .clipShape(TicketShape(tear: 216), style: FillStyle(eoFill: true))
        .overlay { TicketShape(tear: 216).stroke(HuddlStyle.line) }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next up: \(huddl.spoken(.confirmed))")
    }

    private func countdown(from now: Date) -> String {
        let name = HuddlDay.name(of: huddl, now: now), seconds = huddl.attributes.startsAt.timeIntervalSince(now)
        if seconds < 3_600 { return "In \(max(1, Int(seconds / 60))) min" }
        if name == "Today" { return "In \(Int((seconds / 3_600).rounded())) hr" }
        if name == "Tomorrow" { return "Tomorrow" }
        return "In \(max(2, Int((seconds / 86_400).rounded()))) days"
    }
}

nonisolated private struct TicketShape: Shape {
    let tear: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r: CGFloat = 18, notch: CGFloat = 10
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: tear), radius: r)
        path.addArc(center: CGPoint(x: rect.maxX, y: tear), radius: notch, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: tear), radius: r)
        path.addArc(center: CGPoint(x: rect.minX, y: tear), radius: notch, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
        path.closeSubpath()
        return path
    }
}

#Preview { AgendaView().environment(AccountStore()) }
