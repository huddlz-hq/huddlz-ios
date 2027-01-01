import MapKit

/// What someone probably means by the first few letters of a place, best match first.
@MainActor
final class PlaceSuggestions: NSObject, MKLocalSearchCompleterDelegate {
    private let completer = MKLocalSearchCompleter()
    private var waiting: CheckedContinuation<Void, Never>?

    /// Finds up to four places. Whole names and postal codes that suggest nothing are looked up as they are.
    static func places(for request: MKLocalSearch.Request) async throws -> [MKMapItem] {
        let suggestions = await PlaceSuggestions().suggestions(for: request)
        try Task.checkCancellation()
        var found: [MKMapItem] = []
        for suggestion in suggestions.prefix(4) {
            let lookup = MKLocalSearch.Request(completion: suggestion)
            lookup.resultTypes = .address
            guard let item = try? await MKLocalSearch(request: lookup).start().mapItems.first else { continue }
            try Task.checkCancellation()
            if !found.contains(where: { $0.address?.fullAddress == item.address?.fullAddress }) { found.append(item) }
        }
        return found.isEmpty ? try await MKLocalSearch(request: request).start().mapItems : found
    }

    private func suggestions(for request: MKLocalSearch.Request) async -> [MKLocalSearchCompletion] {
        completer.delegate = self
        completer.resultTypes = .address
        completer.addressFilter = request.addressFilter ?? MKAddressFilter(including: [.locality, .postalCode])
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiting = continuation
                completer.queryFragment = request.naturalLanguageQuery ?? ""
            }
        } onCancel: {
            Task { @MainActor in self.finish() }
        }
        return completer.results
    }

    private func finish() {
        completer.cancel()
        waiting?.resume()
        waiting = nil
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { finish() }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) { finish() }
}
