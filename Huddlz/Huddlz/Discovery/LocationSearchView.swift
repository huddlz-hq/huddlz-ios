import SwiftUI

/// Where to look for huddlz.
struct LocationSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var place: DiscoveryPlace?
    @State private var currentLocation = CurrentLocationStore()

    var body: some View {
        PlacePicker(title: "Where to?", subtitle: "Find huddlz near a city or postal code.", prompt: "City or postal code", closeLabel: "Close",
                    resting: place?.sign ?? "near you",
                    emptyAdvice: "Try a city name or postal code.", store: PlaceSearchStore()) { place = $0 } extras: {
            VStack(alignment: .leading, spacing: 10) {
                Button { currentLocation.request() } label: {
                    PlaceRow(title: "Use current location", symbol: "location.fill").surfaceCard()
                }
                .buttonStyle(CardButtonStyle())
                .disabled(currentLocation.isLoading)
                if currentLocation.isLoading { ProgressView("Finding your location…") }
                if let message = currentLocation.errorMessage { ProblemText(message) }
                if place != nil {
                    Button {
                        place = nil
                        dismiss()
                    } label: {
                        PlaceRow(title: "Look anywhere", symbol: "globe.americas.fill").surfaceCard()
                    }
                    .buttonStyle(CardButtonStyle())
                }
            }
        }
        .onChange(of: currentLocation.place) { _, result in
            if let result {
                place = result
                dismiss()
            }
        }
        .onDisappear { currentLocation.cancel() }
    }
}
