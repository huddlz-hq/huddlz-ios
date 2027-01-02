import MapKit
import SwiftUI

struct HuddlLocationView: View {
    @Environment(\.openURL) private var openURL
    @State private var location: HuddlLocationStore

    init(address: String) {
        _location = State(initialValue: HuddlLocationStore(address: address))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let item = location.item {
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: item.location.coordinate,
                    latitudinalMeters: 1_000, longitudinalMeters: 1_000
                )), interactionModes: [.zoom]) {
                    Marker(item.name ?? location.address, coordinate: item.location.coordinate)
                        .tint(HuddlStyle.accent)
                }
                .frame(height: 170)
                .onTapGesture { openMaps() }
            } else if location.isResolving {
                // Keeps the map's place, so nothing below it moves.
                HuddlStyle.inset.frame(height: 170).accessibilityHidden(true)
            }
            Button(action: openMaps) {
                HStack(spacing: 14) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(HuddlStyle.ink)
                        .frame(width: 54, height: 54)
                        .background(HuddlStyle.picked, in: .rect(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 4) {
                        let lines = location.address.split(separator: ",", maxSplits: 1)
                        if lines.count == 2 {
                            Text(String(lines[0])).type(.strong)
                            Text(lines[1].trimmingCharacters(in: .whitespaces)).type(.small).foregroundStyle(HuddlStyle.metadata)
                        } else {
                            Text(location.address).type(.strong)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.up.forward.square")
                }
                .padding(14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(HuddlStyle.text)
            .accessibilityLabel(location.address)
            .accessibilityIdentifier("Open location in Maps")
            .accessibilityHint("Opens this location in Apple Maps")
        }
        .surfaceCard()
        .task { await location.resolve() }
    }

    private func openMaps() {
        location.open(place: { $0.openInMaps(launchOptions: nil) }, search: { openURL($0) })
    }
}
