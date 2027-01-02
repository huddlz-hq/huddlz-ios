import SwiftUI

/// The groups on the page as houses along a street, lit when something is coming up.
struct NeighborhoodStreet: View {
    let groups: [HostingGroup]
    let street: NeighborhoodStore
    let isMember: (HostingGroup) -> Bool
    /// What the sign on an empty lot says.
    let sign: String?
    /// Small houses with no names under them.
    var isFar = false
    /// How far along the street you have walked.
    @Binding var spot: CGFloat
    let open: (HostingGroup) -> Void

    @State private var position = ScrollPosition()
    private var lot: CGFloat { isFar ? 68 : 128 }
    private var houseHeight: CGFloat { lot * 344 / 220 }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 2) {
                ForEach(groups) { group in
                    Button { open(group) } label: { place(group) }
                        .buttonStyle(HouseButtonStyle())
                        .accessibilityLabel("\(group.attributes.name) house")
                        .accessibilityValue(street.next[group.id].map { $0.isLive() ? "Lights on. A huddl is on now" : "Lights on. Next huddl \(HuddlDay.fullName(of: $0)) at \($0.startClock)" } ?? "")
                        .scrollTransition { house, phase in house.scaleEffect(1 - abs(phase.value) * 0.06, anchor: .bottom) }
                }
            }
            .padding(.horizontal, 12)
        }
        .scrollPosition($position)
        .onScrollPhaseChange { _, phase, now in if phase == .idle, !isFar { spot = now.geometry.contentOffset.x } }
        .onAppear { if spot > 0 { position.scrollTo(x: spot) } }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity)
        .frame(height: houseHeight + (isFar ? 14 : 78), alignment: .top)
        .background(alignment: .top) { ground.padding(.top, houseHeight - (isFar ? 30 : 56)) }
        .clipped()
        .overlay(alignment: .top) { if let sign { LotSign(text: sign).padding(.top, max(0, houseHeight - 118)) } }
    }

    /// A hill, the sidewalk the houses stand on, and the street with their names.
    private var ground: some View {
        VStack(spacing: 0) {
            Color.black.opacity(0.07).frame(height: isFar ? 16 : 30)
            Color.black.opacity(0.2).frame(height: isFar ? 18 : 32)
            HuddlStyle.street.frame(height: 130)
        }
    }

    private func place(_ group: HostingGroup) -> some View {
        let next = street.next[group.id]
        return VStack(spacing: 0) {
            HouseView(groupID: group.id, name: group.attributes.name, isLit: next != nil, isQuiet: next == nil && street.knowsEveryone, isYours: isMember(group))
                .frame(width: lot, height: houseHeight)
            if !isFar {
                VStack(spacing: 2) {
                    Text(group.attributes.name)
                        .font(Font(Archivo.font(size: 13.5, weight: 760, width: 102)))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let next {
                        Text(next.isLive() ? "On now" : "\(HuddlDay.shortName(of: next)) \(next.startClock)")
                            .font(Font(Archivo.font(size: 12.5, weight: 650, width: 100)))
                            .foregroundStyle(HuddlStyle.picked)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.top, 14)
                .frame(width: lot - 8)
            }
        }
    }
}

/// A yard sign where a house could be.
private struct LotSign: View {
    let text: String

    var body: some View {
        VStack(spacing: 0) {
            Text(text)
                .type(.smallStrong)
                .multilineTextAlignment(.center)
                .foregroundStyle(HuddlStyle.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(maxWidth: 230)
                .background(.white, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(HuddlStyle.ink, lineWidth: 3) }
            HStack(spacing: 76) { post; post }
        }
        .rotationEffect(.degrees(-2))
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }

    private var post: some View { HuddlStyle.ink.frame(width: 7, height: 44) }
}

private struct HouseButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? -5 : 0)
            .animation(HuddlStyle.spring, value: configuration.isPressed)
    }
}

/// A group's picture, or its house when it has none.
struct GroupTile: View {
    let id: String
    let name: String
    var imageURL: URL?
    var isLit = false
    var size: CGFloat = 88

    var body: some View {
        Group {
            if let imageURL {
                CoverArt(name: name, url: imageURL, isSmall: true)
            } else {
                HuddlStyle.ground.overlay(alignment: .bottom) { HouseView(groupID: id, isLit: isLit).padding(.top, size * 0.06) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.15))
        .accessibilityHidden(true)
    }
}
