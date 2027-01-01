import SwiftUI

struct DiscoveryView: View {
    @Binding var searchText: String
    @State private var isTyping = false
    let root: UUID
    let searchGroups: (String) -> Void
    @Environment(AccountStore.self) private var account
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var store = DiscoveryStore()
    @State private var preferences = DiscoveryPreferences()
    @State private var visibility = DiscoveryScrollVisibility()
    @State private var badgeRefresh = UUID()
    @State private var isChoosingLocation = false
    @State private var plaza = Plaza(people: 420)
    /// What has been typed, once the typing pauses.
    @State private var typed = ""

    @AppStorage("hasSignedIn") private var hasSignedIn = false

    private var badges: SearchBadgeStore { account.searchBadges }

    var body: some View {
        NavigationStack {
            page.navigationDestination(for: Huddl.ID.self) { HuddlDetailView(id: $0, listed: listed($0)) }
        }
        .id(root)
        .task(id: searchText) {
            let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !term.isEmpty {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            }
            typed = term
            preferences.query.text = term
        }
        .task(id: Profile(userID: account.user?.id, savedCity: account.savedCity)) { await preferences.loadProfile(for: account) }
        .sheet(isPresented: $isChoosingLocation) {
            LocationSearchView(place: Binding(get: { preferences.query.place }, set: { preferences.selectPlace($0) }))
        }
    }

    private func listed(_ id: Huddl.ID) -> Huddl? { store.huddlz.first { $0.id == id } }

    private struct Profile: Equatable {
        let userID: String?
        let savedCity: DiscoveryPlace?
    }

    private var page: some View {
        DiscoverPlaza(plaza: plaza, stage: stage, isTyping: isTyping, isNew: account.hasCheckedSession && account.user == nil && !hasSignedIn) {
            VStack(spacing: 8) {
                SearchField(prompt: "Search huddlz", text: $searchText, hint: "Try coffee, salsa or chess", isFocused: $isTyping)
                // Very large filters would leave no room for results over the keyboard.
                if !isTyping || !typeSize.isAccessibilitySize { filters }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 6)
        } results: {
            RelatedSearch(destination: "groups", text: searchText, perform: searchGroups)
            results
        }
        .background { SearchBadgeLoader(store: badges, visibility: visibility, refresh: badgeRefresh) }
        .background { DiscoveryPaginationLoader(store: store, visibility: visibility) }
        .onChange(of: store.isLoading) { _, isLoading in
            if isLoading { visibility.clear() }
        }
        .navigationTitle("Discover")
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
        .refreshable {
            await refresh()
            plaza.cheer()
        }
    }

    private var stage: DiscoverStage {
        let isLooking = store.isLoading || typed != preferences.query.text || searchText.trimmingCharacters(in: .whitespacesAndNewlines) != typed
        return DiscoverStage(words: typed, place: preferences.query.place, isLooking: isLooking,
                             isNarrowed: preferences.query.dates != .upcoming || preferences.query.eventType != nil, found: store.errorMessage == nil ? store.total ?? store.huddlz.count : nil,
                             kinds: DiscoverStage.kinds(of: store.huddlz))
    }

    private func refresh() async {
        await store.refresh(preferences.query, token: await account.browsingToken())
        badgeRefresh = UUID()
    }

    // MARK: Filters

    private var filters: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { dateFilter; typeFilter; locationFilter }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal) {
                    // A long city would push the others out of sight, so it goes last.
                    HStack(spacing: 8) { dateFilter; typeFilter; locationFilter }.padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -16)
            }
        }
        .buttonStyle(CardButtonStyle())
    }

    @ViewBuilder private var locationFilter: some View {
        HStack(spacing: 0) {
            Button { isTyping = false; isChoosingLocation = true } label: {
                FilterChip(title: preferences.query.place?.chipName ?? "Anywhere", symbol: "mappin", isOn: preferences.query.place != nil, isJoined: preferences.query.place != nil)
            }
            .accessibilityLabel("Location: \(preferences.query.place?.name ?? "Anywhere")")
            if preferences.query.place != nil {
                Button { preferences.selectPlace(nil) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(HuddlStyle.ink)
                        .frame(width: 36, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Clear location")
            }
        }
        .background { if preferences.query.place != nil { Capsule().fill(HuddlStyle.picked).padding(.vertical, 2) } }
        if preferences.query.place != nil {
            Menu {
                Picker("Distance", selection: $preferences.query.distanceMiles) {
                    ForEach([5, 10, 25, 50, 100], id: \.self) { miles in
                        Text("\(miles) miles").tag(miles)
                    }
                }
            } label: {
                FilterChip(title: "\(preferences.query.distanceMiles) mi", opensMenu: true, isOn: true)
            }
            .accessibilityLabel("Distance: \(preferences.query.distanceMiles) miles")
        }
    }

    private var dateFilter: some View {
        Menu {
            Picker("When", selection: $preferences.query.dates) {
                ForEach(DiscoveryDates.allCases) { date in Text(date.title).tag(date) }
            }
        } label: {
            FilterChip(title: preferences.query.dates == .upcoming ? "Any day" : preferences.query.dates.title, opensMenu: true, isOn: preferences.query.dates != .upcoming)
        }
        .accessibilityLabel("When: \(preferences.query.dates.title)")
    }

    private var typeFilter: some View {
        Menu {
            Picker("Type", selection: $preferences.query.eventType) {
                Text("Any type").tag(nil as EventType?)
                ForEach(EventType.allCases) { type in Text(type.title).tag(Optional(type)) }
            }
        } label: {
            FilterChip(title: preferences.query.eventType?.title ?? "Any type", opensMenu: true, isOn: preferences.query.eventType != nil)
        }
        .accessibilityLabel("Type: \(preferences.query.eventType?.title ?? "Any type")")
    }

    // MARK: Results

    @ViewBuilder private var results: some View {
        if let message = store.refreshError {
            VStack(spacing: 8) {
                if store.isRefreshing {
                    ProgressView("Refreshing huddlz…")
                } else {
                    Text("Couldn’t refresh huddlz.").type(.strong)
                    Text(message).type(.small).foregroundStyle(HuddlStyle.metadata)
                    Button("Try refreshing again") {
                        Task { await refresh() }
                    }
                    .quietAction()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        if store.isLoading || !account.hasCheckedSession {
            LoadingCards(label: "Finding huddlz…")
                .padding(.top, 14)
                .accessibilityIdentifier("discovery-loading")
        } else if let message = store.errorMessage {
            PlazaMessage(title: "Couldn’t load huddlz", message: message) {
                Button("Try again") { Task { await store.search(preferences.query, token: await account.browsingToken()) } }
                    .primaryAction()
            }
        } else if store.huddlz.isEmpty {
            noResults
        } else {
            // A search wants a list to scan. Browsing opens with something to look at.
            let featured = typed.isEmpty ? store.huddlz.first : nil
            if let first = featured {
                card(first) { attendance in FeaturedHuddl(huddl: first, attendance: attendance) }
                    .padding(.vertical, 12)
            }
            ForEach(HuddlDay.days(for: Array(store.huddlz.dropFirst(featured == nil ? 0 : 1)))) { day in
                DayHeading(name: day.name, date: day.date).padding(.bottom, 10)
                ForEach(day.huddlz) { huddl in
                    card(huddl) { attendance in HuddlCard(huddl: huddl, attendance: attendance, showsDate: false) }
                        .padding(.bottom, 10)
                }
            }
            if let message = store.moreError {
                Text(message).type(.small).foregroundStyle(HuddlStyle.metadata)
            }
            DiscoveryPaginationFooter(store: store)
        }
    }

    private func card<Card: View>(_ huddl: Huddl, @ViewBuilder _ content: @escaping (AttendanceState?) -> Card) -> some View {
        NavigationLink(value: huddl.id) { SearchBadgeCard(id: huddl.id, store: badges, content: content) }
            .buttonStyle(CardButtonStyle())
            // Or the keyboard would be back when they are.
            .simultaneousGesture(TapGesture().onEnded { isTyping = false })
            .accessibilityIdentifier("huddl-\(huddl.id)")
            .onScrollVisibilityChange(threshold: 0.1) { visible in
                visibility.setVisible(visible, for: huddl.id)
            }
    }

    private var noResults: some View {
        VStack(spacing: 14) {
            // The headline has already said that there is nothing.
            Text(preferences.query.advice)
                .type(.body)
                .foregroundStyle(HuddlStyle.soft)
                .multilineTextAlignment(.center)
            if preferences.query != DiscoveryQuery() {
                Button("Clear search and filters") { searchText = ""; preferences.selectPlace(nil); preferences.query = DiscoveryQuery() }
                    .quietAction()
            }
        }
        .padding(.vertical, 36)
        .frame(maxWidth: .infinity)
    }
}

/// The plaza at the top of Discover, with everything else sliding over it.
private struct DiscoverPlaza<Search: View, Results: View>: View {
    let plaza: Plaza
    let stage: DiscoverStage
    let isTyping: Bool
    /// Someone who may not know yet what huddlz is.
    let isNew: Bool
    @ViewBuilder let search: () -> Search
    @ViewBuilder let results: () -> Results
    @State private var beat = 0
    @State private var headerHeight: CGFloat = 90
    @State private var visits = 0
    @AppStorage("hasJoinedThePlaza") private var hasJoined = false
    @AppStorage("plazaIsPaused") private var isPaused = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Someone looking for something needs the results more than the plaza.
    private var isSearching: Bool { isTyping || !stage.words.isEmpty }

    private var givesWay: Bool { isSearching && typeSize.isAccessibilitySize }

    private var current: DiscoverStage {
        var now = stage
        now.beat = beat
        return now
    }

    var body: some View {
        GeometryReader { screen in
            let top = screen.safeAreaInsets.top
            BandPage {
                // Very large words and results need all the room there is.
                if !givesWay {
                    PlazaView(plaza: plaza, show: current.show, clear: EdgeInsets(top: top + headerHeight + 4, leading: 24, bottom: isSearching ? 30 : 52, trailing: 24), isStill: isPaused)
                }
            } band: {
                VStack(spacing: 0) {
                    BandHeader(title: current.headline, subtitle: isNew && !isSearching ? "Find and join small local gatherings." : nil, isSmall: isSearching)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    Color.clear
                        .frame(height: givesWay ? 28 : isSearching ? 112 : max(190, screen.size.height * 0.41 - headerHeight))
                        .contentShape(.rect)
                        .onTapGesture(coordinateSpace: .global) { spot in
                            plaza.bringYou(to: spot)
                            hasJoined = true
                            visits += 1
                        }
                        .accessibilityElement()
                        .accessibilityLabel(current.spoken)
                        .accessibilityAddTraits(.isImage)
                        .accessibilityAction(named: "Join in") { plaza.bringYouIn() }
                        .overlay(alignment: .bottomTrailing) { if !isSearching { controls } }
                }
            } pinned: {
                search()
            } content: {
                results()
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: visits)
        .task(id: Cue(stage: stage, isStill: reduceMotion || isPaused)) {
            beat = 0
            // Still crowds stay on the first thing worth seeing.
            if reduceMotion || isPaused {
                beat = stage.words.isEmpty ? 0 : 1
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(stage.words.isEmpty ? (beat % 2 == 0 ? 6 : 9) : 2.4))
                guard !Task.isCancelled else { return }
                beat += 1
                if !stage.words.isEmpty, !stage.isLooking { return }
            }
        }
    }

    private struct Cue: Equatable { let stage: DiscoverStage; let isStill: Bool }

    private var controls: some View {
        HStack(spacing: 8) {
            if !hasJoined, !reduceMotion, !isPaused {
                Text("Tap the plaza to join in")
                    .type(.tinyStrong)
                    .foregroundStyle(HuddlStyle.onGround)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(HuddlStyle.plazaGround(colorScheme).opacity(0.85), in: .capsule)
                    .padding(.leading, -10)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            if !reduceMotion {
                Button { isPaused.toggle() } label: {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(HuddlStyle.onGround)
                        .frame(width: 32, height: 32)
                        .background(HuddlStyle.onGround.opacity(0.1), in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(CardButtonStyle())
                .accessibilityLabel(isPaused ? "Play animation" : "Pause animation")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.bottom, 2)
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
                    .quietAction()
                    .disabled(store.isRefreshing)
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        }
    }
}
