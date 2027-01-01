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
    /// What they signed up for, such as "Coffee with neighbors".
    var going: String?
    let onFinish: () -> Void

    var body: some View {
        PlazaSheet(title: editing ? "Home city" : "Where should we find huddlz?",
                   subtitle: editing ? "We’ll use this city for nearby huddlz unless you choose another location in Discover." : going.map { "One last step before \($0). Choose a city to find more nearby." } ?? "Choose a city to find huddlz nearby. You can change it anytime in Account.",
                   word: cityWord) {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                if editing, selectedCity == nil, let city = account.homeCity {
                    Label(city.name, systemImage: "house").type(.strong)
                }
                if let selectedCity {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your home city").type(.small).foregroundStyle(HuddlStyle.metadata)
                        Text(selectedCity.name).type(.section)
                        Text("Visiting? Choose the city you call home.")
                            .type(.small).foregroundStyle(HuddlStyle.metadata)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard()
                    if saveFailed {
                        Text("Couldn’t save your city. Try again, or do this later.")
                            .foregroundStyle(HuddlStyle.metadata)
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
                            .type(.strong)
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
                .quietAction()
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
                .quietAction()
                .disabled(isDetecting)
                if isDetecting { ProgressView("Finding your city…") }
                if let message = lookupError {
                    ProblemText(message)
                }
                if isSaving { ProgressView("Saving your city…") }
                Button { cancelLookup(); onFinish() } label: {
                    Text(editing ? "Cancel" : "Not now").sheetLink()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(isSaving)
        }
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
            PlacePicker(title: "Choose a city", subtitle: "The place you call home.", prompt: "City", closeLabel: "Cancel", resting: "where?",
                        emptyAdvice: "Try a city name and state or country.", store: PlaceSearchStore(citiesOnly: true)) { city in
                selectedCity = city
                saveFailed = false
            } extras: { EmptyView() }
        }
    }

    /// The crowd spells the city you call home.
    private var cityWord: String {
        let city = selectedCity?.name ?? (editing ? account.homeCity?.name : nil)
        return city?.split(separator: ",").first.map(String.init) ?? "home"
    }

    private func cancelLookup() {
        isDetecting = false
        currentLocation.cancel()
        lookupTask?.cancel()
        lookupTask = nil
        lookupError = nil
    }

}
