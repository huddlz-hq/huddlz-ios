import SwiftUI

struct SignupLocationView: View {
    @Environment(AccountStore.self) private var account
    @State private var currentLocation = CurrentLocationStore()
    @State private var lookupTask: Task<Void, Never>?
    @State private var isDetecting = false
    @State private var lookupError: String?
    @State private var selectedCity: DiscoveryPlace?
    @State private var isChoosingCity = false
    @State private var isSaving = false
    @State private var saveFailed = false
    var editing = false
    let onFinish: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.largeTitle)
                    .foregroundStyle(HuddlStyle.accent)
                    .accessibilityHidden(true)
                Text(editing ? "Home city" : "Where should we find huddlz?")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(editing ? "We’ll use this city for nearby huddlz unless you choose another location in Discover." : "Choose a city to find huddlz nearby. You can change it anytime in Account.")
                    .foregroundStyle(.secondary)
                if editing, selectedCity == nil, let city = account.homeCity {
                    Label(city.name, systemImage: "house").font(.headline)
                }
                if let selectedCity {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your home city").font(.subheadline).foregroundStyle(.secondary)
                        Text(selectedCity.name).font(.title3.bold())
                        Text("Visiting? Choose the city you call home.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard()
                    if saveFailed {
                        Text("Couldn’t save your city. Try again, or do this later.")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        cancelLookup()
                        isSaving = true
                        Task {
                            defer { isSaving = false }
                            do {
                                try await account.saveHomeLocation(selectedCity)
                                onFinish()
                            } catch {
                                saveFailed = true
                            }
                        }
                    } label: {
                        Text(saveFailed ? "Retry" : "Save home city")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .primaryAction()
                }
                Button {
                    cancelLookup()
                    isChoosingCity = true
                } label: {
                    Label("Choose a city", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                Button {
                    lookupError = nil
                    isDetecting = true
                    currentLocation.request()
                    if let message = currentLocation.errorMessage {
                        lookupError = message
                        isDetecting = false
                    }
                } label: {
                    Label("Use current location", systemImage: "location.fill")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .disabled(isDetecting)
                if isDetecting { ProgressView("Finding your city…") }
                if let message = lookupError {
                    Text(message).foregroundStyle(.secondary)
                }
                if isSaving { ProgressView("Saving your city…") }
                Button { cancelLookup(); onFinish() } label: {
                    Text(editing ? "Cancel" : "Not now").sheetLink()
                }
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .disabled(isSaving)
        }
        .presentationBackground(HuddlStyle.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
        .onChange(of: currentLocation.errorMessage) { _, message in
            if let message {
                lookupError = message
                isDetecting = false
            }
        }
        .onChange(of: currentLocation.place) { _, place in
            guard isDetecting, let place else { return }
            lookupTask = Task {
                do {
                    let city = try await HomeCityLookup().city(near: place)
                    guard !Task.isCancelled else { return }
                    selectedCity = city
                    saveFailed = false
                } catch {
                    guard !Task.isCancelled else { return }
                    lookupError = "Your city couldn’t be found. Try again or choose a city."
                }
                isDetecting = false
            }
        }
        .onDisappear { cancelLookup() }
        .sheet(isPresented: $isChoosingCity) {
            SignupCitySearchView { city in
                selectedCity = city
                saveFailed = false
            }
        }
    }
    private func cancelLookup() {
        isDetecting = false
        currentLocation.cancel()
        lookupTask?.cancel()
        lookupTask = nil
        lookupError = nil
    }

}

private struct SignupCitySearchView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = PlaceSearchStore(citiesOnly: true)
    @State private var text = ""
    @State private var search = Search()
    let onSelect: (DiscoveryPlace) -> Void

    private struct Search: Equatable {
        var text = ""
        var id = UUID()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    SearchField(prompt: "City", text: $text)
                        .onSubmit { submit() }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if store.isLoading {
                    ProgressView("Finding cities…")
                } else if let message = store.errorMessage {
                    Text(message)
                    Button("Try again", action: submit)
                } else if store.didSearch && store.places.isEmpty {
                    ContentUnavailableView("No cities found", systemImage: "mappin.slash",
                                           description: Text("Try a city name and state or country."))
                } else {
                    ForEach(store.places, id: \.self) { city in
                        Button {
                            onSelect(city)
                            dismiss()
                        } label: {
                            Label(city.name, systemImage: "mappin.and.ellipse")
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Choose a city")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onChange(of: text) { _, _ in store.clear() }
            .task(id: search) { await store.search(search.text) }
        }
    }

    private func submit() { search = Search(text: text) }
}
