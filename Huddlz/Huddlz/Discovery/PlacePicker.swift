import SwiftUI

/// Finding a place by name. The crowd spells it while you type.
struct PlacePicker<Extras: View>: View {
    let title: String
    let subtitle: String
    let prompt: String
    let closeLabel: String
    /// What the crowd spells until something is typed.
    let resting: String
    let emptyAdvice: String
    @State var store: PlaceSearchStore
    let choose: (DiscoveryPlace) -> Void
    /// Other ways to pick, between the field and what was found.
    @ViewBuilder let extras: () -> Extras
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var request = SearchRequest()

    private struct SearchRequest: Equatable {
        var text = ""
        var id = UUID()
    }

    private var term: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        PlazaSheet(title: title, subtitle: subtitle, word: term.isEmpty ? resting : term) {
            CloseButton(label: closeLabel, background: HuddlStyle.surface) { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                SearchField(prompt: prompt, text: $text, startsFocused: true)
                    .onSubmit { submit() }
                if term.isEmpty { extras() }
                found
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: text) { _, _ in store.clear() }
        .task(id: text) {
            guard term.count > 2 else { return }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled, request.text != text { submit() }
        }
        .task(id: request) { await store.search(request.text) }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var found: some View {
        if store.isLoading {
            ProgressView("Finding places…").frame(maxWidth: .infinity, minHeight: 80)
        } else if let message = store.errorMessage {
            VStack(alignment: .leading, spacing: 12) {
                Text(message)
                Button("Try again", action: submit).quietAction()
            }
        } else if store.didSearch && store.places.isEmpty {
            VStack(spacing: 4) {
                Text("No places found").type(.section)
                Text(emptyAdvice).foregroundStyle(HuddlStyle.metadata)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 120)
        } else if !store.places.isEmpty {
            VStack(spacing: 0) {
                ForEach(store.places, id: \.self) { place in
                    if place != store.places.first { HuddlStyle.line.frame(height: 1).padding(.leading, 52) }
                    Button {
                        choose(place)
                        dismiss()
                    } label: {
                        PlaceRow(title: place.name, symbol: "mappin.and.ellipse")
                    }
                    .buttonStyle(CardButtonStyle())
                }
            }
            .surfaceCard()
        }
    }

    private func submit() { request = SearchRequest(text: text) }
}

struct PlaceRow: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).frame(width: 22).accessibilityHidden(true)
            Text(title).type(.strong).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .foregroundStyle(HuddlStyle.text)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(.rect)
    }
}
