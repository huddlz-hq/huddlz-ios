import SwiftUI

struct DiscoveryView: View {
    @State private var isShowingAccount = false
    @State private var store = DiscoveryStore()
    @State private var badges = SearchBadgeStore()
    @State private var badgeRefresh = UUID()
    @State private var searchText = ""
    @State private var preferences = DiscoveryPreferences()
    @Environment(AccountStore.self) private var account
    @State private var isChoosingLocation = false
    @State private var visibility = DiscoveryScrollVisibility()

    var body: some View {
        NavigationStack {
            discoveryContent
        }
        .onChange(of: searchText) { _, value in
            if value.isEmpty { preferences.query.text = "" }
        }
        .task(id: Profile(userID: account.user?.id, savedCity: account.savedCity)) { await preferences.loadProfile(for: account) }
        .sheet(isPresented: $isShowingAccount) { AccountView() }
        .sheet(isPresented: $isChoosingLocation) {
            LocationSearchView(place: Binding(get: { preferences.query.place }, set: { preferences.selectPlace($0) }))
        }
    }

    private struct Profile: Equatable {
        let userID: String?
        let savedCity: DiscoveryPlace?
    }

    private var discoveryContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if #unavailable(iOS 27) {
                    FeedSearchBar(text: $searchText) { preferences.query.text = searchText }
                        .padding(.horizontal, -8)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Find your people.")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("Find a huddl worth showing up to.")
                        .foregroundStyle(.secondary)
                }
                filters
                if !preferences.query.text.isEmpty { searchSummary }
                results
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .padding(.top, 8)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background { AmbientBackground() }
        .background { SearchBadgeLoader(store: badges, visibility: visibility, refresh: badgeRefresh) }
        .background { DiscoveryPaginationLoader(store: store, visibility: visibility) }
        .onChange(of: store.isLoading) { _, isLoading in
            if isLoading { visibility.clear() }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                BrandWordmark()
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .topBarTrailing) {
                AccountButton { isShowingAccount = true }
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .modifier(DiscoverySearch(text: $searchText) { preferences.query.text = searchText })
        // The first search waits for the saved session check, so it runs once, as the right person.
        .task(id: SearchRequest(query: preferences.query, userID: account.user?.id, isReady: account.hasCheckedSession)) {
            guard account.hasCheckedSession else { return }
            await store.load(preferences.query, token: await account.browsingToken())
        }
        // A block or unblock clears pre-block cards and supersedes any earlier search or refresh.
        .onChange(of: account.blockRevision) {
            Task {
                guard account.hasCheckedSession else { return }
                await store.search(preferences.query, token: await account.browsingToken())
                badgeRefresh = UUID()
            }
        }
        .refreshable { await refresh() }
        .navigationDestination(for: Huddl.ID.self) { HuddlDetailView(id: $0) }
    }

    private func refresh() async {
        await store.refresh(preferences.query, token: await account.browsingToken())
        badgeRefresh = UUID()
    }

    // Filters are glass chips in one row that scrolls sideways; a chosen filter keeps the accent so it stands out.
    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    locationFilter
                    dateFilter
                    typeFilter
                }
            }
            .buttonStyle(.glass)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder private var locationFilter: some View {
        Button { isChoosingLocation = true } label: {
            Label(preferences.query.place?.name ?? "Anywhere", systemImage: "mappin.and.ellipse")
                .lineLimit(1)
                .frame(minHeight: 32)
        }
        .foregroundStyle(preferences.query.place == nil ? Color.primary : HuddlStyle.accent)
        .accessibilityLabel("Location: \(preferences.query.place?.name ?? "Anywhere")")
        if preferences.query.place != nil {
            Menu {
                Picker("Distance", selection: $preferences.query.distanceMiles) {
                    ForEach([5, 10, 25, 50, 100], id: \.self) { miles in
                        Text("\(miles) miles").tag(miles)
                    }
                }
            } label: {
                Text("Within \(preferences.query.distanceMiles) miles").frame(minHeight: 32)
            }
            .accessibilityLabel("Distance: \(preferences.query.distanceMiles) miles")
            Button("Clear location") { preferences.selectPlace(nil) }
                .frame(minHeight: 32)
        }
    }

    /// Once the keyboard closes the search field can minimize, so the results say what they match.
    private var searchSummary: some View {
        HStack(spacing: 12) {
            Text("Results for “\(preferences.query.text)”")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 8)
            Button("Clear search") {
                searchText = ""
                preferences.query.text = ""
            }
            .font(.subheadline)
        }
    }

    private var dateFilter: some View {
        Menu {
            Picker("When", selection: $preferences.query.dates) {
                ForEach(DiscoveryDates.allCases) { date in Text(date.title).tag(date) }
            }
        } label: {
            Label(preferences.query.dates == .upcoming ? "Date" : preferences.query.dates.title, systemImage: "calendar")
                .frame(minHeight: 32)
        }
        .foregroundStyle(preferences.query.dates == .upcoming ? Color.primary : HuddlStyle.accent)
        .accessibilityLabel("When: \(preferences.query.dates.title)")
    }

    private var typeFilter: some View {
        Menu {
            Picker("Event type", selection: $preferences.query.eventType) {
                Text("All types").tag(nil as EventType?)
                ForEach(EventType.allCases) { type in Text(type.title).tag(Optional(type)) }
            }
        } label: {
            Label(preferences.query.eventType?.title ?? "Type", systemImage: "person.2")
                .frame(minHeight: 32)
        }
        .foregroundStyle(preferences.query.eventType == nil ? Color.primary : HuddlStyle.accent)
        .accessibilityLabel("Event type: \(preferences.query.eventType?.title ?? "All types")")
    }

    @ViewBuilder private var results: some View {
        if let message = store.refreshError {
            VStack(spacing: 8) {
                if store.isRefreshing {
                    ProgressView("Refreshing huddlz…")
                } else {
                    Text("Couldn’t refresh huddlz.").font(.headline)
                    Text(message).foregroundStyle(.secondary)
                    Button("Try refreshing again") {
                        Task { await refresh() }
                    }
                    .buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity)
        }
        if store.isLoading || !account.hasCheckedSession {
            ProgressView("Finding huddlz…")
                .frame(maxWidth: .infinity, minHeight: 180)
                .accessibilityIdentifier("discovery-loading")
        } else if let message = store.errorMessage {
            ContentUnavailableView {
                Label("Couldn’t load huddlz", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await store.search(preferences.query, token: await account.browsingToken()) } }
                    .primaryAction()
            }
        } else if store.huddlz.isEmpty {
            ContentUnavailableView {
                Label("No huddlz found", systemImage: "magnifyingglass")
            } description: {
                Text(preferences.query.place == nil
                     ? "Try another search, a different event type, or a wider date range."
                     : "Try a wider distance, another place, or different search filters.")
            } actions: {
                if preferences.query != DiscoveryQuery() {
                    Button("Clear search and filters") { searchText = ""; preferences.selectPlace(nil); preferences.query = DiscoveryQuery() }
                        .buttonStyle(.glass)
                }
            }
        } else {
            Group {
                ForEach(store.huddlz) { huddl in
                    NavigationLink(value: huddl.id) { SearchBadgeCard(huddl: huddl, store: badges) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("huddl-\(huddl.id)")
                        .onScrollVisibilityChange(threshold: 0.1) { visible in
                            visibility.setVisible(visible, for: huddl.id)
                        }
                }
                if let message = store.moreError {
                    Text(message).foregroundStyle(.secondary)
                }
                DiscoveryPaginationFooter(store: store)
            }
        }
    }
}

// On iOS 26, the navigation drawer can trap the lazy feed in a layout loop while paging.
private struct DiscoverySearch: ViewModifier {
    @Binding var text: String
    let submit: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content
                .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search huddlz")
                .onSubmit(of: .search, submit)
        } else {
            content.scrollDismissesKeyboard(.immediately)
        }
    }
}

private struct FeedSearchBar: UIViewRepresentable {
    @Binding var text: String
    let submit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        bar.placeholder = "Search huddlz"
        bar.delegate = context.coordinator
        return bar
    }

    func updateUIView(_ bar: UISearchBar, context: Context) {
        context.coordinator.field = self
        if bar.text != text { bar.text = text }
    }

    final class Coordinator: NSObject, UISearchBarDelegate {
        var field: FeedSearchBar
        init(_ field: FeedSearchBar) { self.field = field }

        func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
            field.text = searchText
        }

        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            searchBar.resignFirstResponder()
            field.submit()
        }
    }
}

private struct SearchRequest: Equatable {
    let query: DiscoveryQuery
    let userID: String?
    let isReady: Bool
}

// Keep pagination triggers outside the lazy scroll stack so scroll visibility updates do not rebuild Discover.
private struct DiscoveryPaginationLoader: View {
    let store: DiscoveryStore
    let visibility: DiscoveryScrollVisibility

    private var automaticNextPage: URL? {
        guard !store.isRefreshing,
              store.moreError == nil,
              let lastID = store.huddlz.last?.id,
              visibility.huddlIDs.contains(lastID) else { return nil }
        return store.nextPage
    }

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: automaticNextPage, initial: true) { _, next in
                guard let next else { return }
                Task {
                    guard automaticNextPage == next else { return }
                    await store.loadMore()
                }
            }
    }
}

// Keep pagination observation separate from the view that owns native refresh.
private struct DiscoveryPaginationFooter: View {
    let store: DiscoveryStore

    var body: some View {
        if store.nextPage != nil {
            ZStack {
                if store.isLoadingMore {
                    ProgressView("Loading more…")
                        .accessibilityIdentifier("pagination-loading")
                } else if store.moreError != nil {
                    Button("Try loading more again") {
                        Task { await store.loadMore() }
                    }
                    .buttonStyle(.glass)
                    .disabled(store.isRefreshing)
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        }
    }
}
