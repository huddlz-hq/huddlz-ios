import SwiftUI

/// One huddl in a list: its picture, whose it is, and when and where.
struct HuddlCard: View {
    let huddl: Huddl
    var attendance: AttendanceState?
    /// Leave the date out when a heading above already gives it.
    var showsDate = true
    var showsGroup = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if !typeSize.isAccessibilitySize {
                CoverArt(name: huddl.title, url: huddl.imageURL, group: huddl.hostName ?? "", isSmall: true)
                    .frame(width: 88, height: 88)
                    .clipShape(.rect(cornerRadius: 13))
            }
            VStack(alignment: .leading, spacing: 4) {
                if showsGroup, let group = huddl.hostName {
                    Text(group).type(.tiny).foregroundStyle(HuddlStyle.metadata).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                }
                Text(huddl.title).type(.card).foregroundStyle(HuddlStyle.text).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Text(huddl.when(withDate: showsDate)).type(.tinyStrong).foregroundStyle(HuddlStyle.soft)
                Text(huddl.venueLine).type(.tiny).foregroundStyle(HuddlStyle.metadata).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                if huddl.isLive() || isMine {
                    HStack(spacing: 6) {
                        if huddl.isLive() { LivePill() }
                        if let attendance { AttendancePill(attendance: attendance) }
                    }
                    .padding(.top, 2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .padding(.trailing, 4)
        .surfaceCard()
        .contentShape(.rect(cornerRadius: HuddlStyle.cardRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(huddl.spoken(attendance))
    }

    private var isMine: Bool { attendance == .confirmed || attendance == .waitlisted }
}

/// The first huddl on the page gets the room to show off.
struct FeaturedHuddl: View {
    let huddl: Huddl
    var attendance: AttendanceState?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoverArt(name: huddl.title, url: huddl.imageURL, group: huddl.hostName ?? "")
                .aspectRatio(16 / 8.8, contentMode: .fit)
                .overlay(alignment: .topLeading) { DateStamp(date: huddl.attributes.startsAt, timeZone: huddl.timeZone, size: 60, background: huddl.imageURL == nil ? .white : HuddlStyle.picked).padding(12) }
                .overlay(alignment: .topTrailing) {
                    VStack(alignment: .trailing, spacing: 6) {
                        if huddl.isLive() { LivePill() }
                        TintPill(title: huddl.attributes.eventType.title, tint: HuddlStyle.ink, fill: .white)
                        if let attendance { AttendancePill(attendance: attendance) }
                    }
                    .padding(12)
                }
            VStack(alignment: .leading, spacing: 5) {
                if let group = huddl.hostName { Text(group).type(.small).foregroundStyle(HuddlStyle.metadata) }
                Text(huddl.title).type(.section).foregroundStyle(HuddlStyle.text)
                Text("\(huddl.isLive() ? huddl.clock() : "\(huddl.startTime) \(huddl.timeZoneLabel)") · \(huddl.venueLine)").type(.small).foregroundStyle(HuddlStyle.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
        .contentShape(.rect(cornerRadius: HuddlStyle.cardRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(huddl.spoken(attendance))
    }
}

extension Huddl {
    /// "Fri, Sep 11 · 8:00 AM CDT", or only the time under a date heading.
    func when(withDate: Bool = true) -> String {
        var format = Date.FormatStyle()
        format.timeZone = timeZone
        if isLive() { return clock() }
        let clock = "\(startClock) \(timeZoneLabel)"
        guard withDate else { return clock }
        return "\(attributes.startsAt.formatted(format.weekday(.abbreviated).month(.abbreviated).day())) · \(clock)"
    }

    var venueLine: String { attributes.eventType == .hybrid ? "\(venueName) + online" : venueName }

    /// Everything a card shows, in the order you would say it.
    func spoken(_ attendance: AttendanceState?) -> String {
        var parts = [title, hostName, when(), venueLine].compactMap(\.self)
        if isLive() { parts.insert("Live now", at: 1) }
        if attendance == .confirmed { parts.append("Going") }
        if attendance == .waitlisted { parts.append("Waitlisted") }
        return parts.joined(separator: ", ")
    }
}

/// A day in a list: its name, then the date.
struct DayHeading: View {
    let name: String
    let date: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { words }
            VStack(alignment: .leading, spacing: 2) { words }
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var words: some View {
        Text(name).type(.section).foregroundStyle(HuddlStyle.text)
        Text(date).type(.small).foregroundStyle(HuddlStyle.metadata)
    }
}

/// Nothing to show, said by someone standing on the plaza rather than by a gray icon.
struct PlazaMessage<Actions: View>: View {
    let title: String
    let message: String
    var kind = PlazaKind.chat
    /// Leave the picture out where there is one already.
    var showsScene = true
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 14) {
            if showsScene {
                PlazaStill(name: title, group: kind.rawValue, isSmall: true)
                    .frame(width: 148, height: 148)
                    .clipShape(.circle)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 6) {
                Text(title).type(.section).foregroundStyle(HuddlStyle.text).accessibilityAddTraits(.isHeader)
                Text(message).type(.body).foregroundStyle(HuddlStyle.metadata)
            }
            .multilineTextAlignment(.center)
            actions()
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
    }
}

extension PlazaMessage where Actions == EmptyView {
    init(title: String, message: String, kind: PlazaKind = .chat) {
        self.init(title: title, message: message, kind: kind) { EmptyView() }
    }
}

/// Cards on their way: the shape of a list, breathing.
struct LoadingCards: View {
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 13).fill(HuddlStyle.inset).frame(width: 88, height: 88)
                    VStack(alignment: .leading, spacing: 9) {
                        Capsule().fill(HuddlStyle.inset).frame(width: 90, height: 11)
                        Capsule().fill(HuddlStyle.inset).frame(width: row.isMultiple(of: 2) ? 200 : 160, height: 17)
                        Capsule().fill(HuddlStyle.inset).frame(width: 130, height: 11)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .surfaceCard()
            }
        }
        .phaseAnimator([1.0, 0.55]) { cards, phase in cards.opacity(reduceMotion ? 1 : phase) } animation: { _ in .easeInOut(duration: 0.9) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
