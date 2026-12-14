import SwiftUI

struct HuddlCard: View {
    let huddl: Huddl
    var attendance: AttendanceState?
    var showsDate = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            if !typeSize.isAccessibilitySize {
                CoverArt(name: huddl.title, url: huddl.imageURL)
                    .frame(width: 74, height: 74)
                    .clipShape(.rect(cornerRadius: 16))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(time)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(HuddlStyle.accent)
                Text(huddl.title)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                Text(venue)
                    .font(.subheadline)
                    .foregroundStyle(HuddlStyle.metadata)
                if let attendance, attendance != .none {
                    Label(attendance == .confirmed ? "Going" : "Waitlisted", systemImage: attendance.symbol)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(attendance == .confirmed ? HuddlStyle.accent : HuddlStyle.hybrid)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(.quaternary).frame(height: 0.5)
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : 88)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        var format = Date.FormatStyle()
        format.timeZone = huddl.timeZone
        let date = huddl.attributes.startsAt.formatted(format.weekday(.abbreviated).month(.abbreviated).day())
        let clock = "\(huddl.startClock) \(huddl.timeZoneLabel)"
        return showsDate ? "\(date) · \(clock)" : clock
    }

    private var venue: String {
        if huddl.attributes.eventType == .hybrid { return "\(huddl.venueName) + online" }
        return huddl.venueName
    }
}
