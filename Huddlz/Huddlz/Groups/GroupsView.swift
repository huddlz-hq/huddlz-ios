import SwiftUI

struct GroupsView: View {
    @Binding var search: String
    let searchHuddlz: (String) -> Void
    @Environment(AccountStore.self) private var account
    @State private var store = GroupsStore()
    @State private var memberships = GroupsStore()
    @State private var street = NeighborhoodStore()
    @State private var retry = UUID()
    @State private var mine = false
    @State private var path: [GroupRoute] = []
    @State private var isTyping = false
    /// Where you had walked to, kept for when you come back out of a house.
    @State private var spot: CGFloat = 0

    private var current: GroupsStore { mine ? memberships : store }
    private var groups: [HostingGroup] { mine ? memberships.matching(search) : store.groups }
    /// On an empty lot, once it is sure to be empty.
    private var sign: String? {
        guard groups.isEmpty, !current.isLoading, !current.loadFailed else { return nil }
        if mine, account.user != nil, !hasMemberships { return nil }
        if !search.isEmpty { return "Nobody by that name on this street" }
        return mine ? "Your first group goes here" : "Room for the first group"
    }
    private var isSearching: Bool { isTyping || !search.isEmpty }
    private var hasMemberships: Bool { account.user != nil && memberships.loadedUserID == account.user?.id }

    var body: some View {
        NavigationStack(path: $path) {
            BandPage {
                VStack(alignment: .leading, spacing: isSearching ? 0 : 10) {
                    // Two lines either way, so switching doesn’t move the street.
                    BandHeader(title: isSearching ? (mine ? "Your street" : "The neighborhood") : mine ? "Your\nstreet" : "The\nneighborhood",
                               subtitle: isSearching ? nil : subtitle, isSmall: isSearching)
                    // The street stays, houses or not, so nothing jumps. A search sees it from farther off, to leave room for the list.
                    NeighborhoodStreet(groups: groups, street: street, isMember: isMember, sign: sign, isFar: isSearching, spot: $spot) { open($0) }
                }
            } pinned: {
                VStack(spacing: 10) {
                    SearchField(prompt: "Search groups", text: $search, isFocused: $isTyping)
                    GroupScope(mine: $mine)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)
            } content: {
                RelatedSearch(destination: "huddlz", text: search, perform: searchHuddlz)
                if mine {
                    SignedInContent(title: "Sign in to see your groups", kind: .camp,
                                    description: "Groups you join will appear here.", showsScene: false) { LazyVStack(spacing: 0) { list } }
                } else {
                    list
                }
            }
            .navigationTitle("Groups")
            .navigationDestination(for: GroupRoute.self) { route in GroupDetailView(id: route.id) }
            .task(id: mine ? nil : search) {
                guard !mine else { return }
                if !search.isEmpty {
                    do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                }
                await store.browse(search)
            }
            .task(id: RequestID(userID: account.user?.id, retry: retry, memberships: account.membershipRevision)) {
                await memberships.loadMemberships(account: account)
            }
            .task(id: StreetID(userID: account.user?.id, isReady: account.hasCheckedSession, blocks: account.blockRevision)) {
                guard account.hasCheckedSession else { return }
                await street.load(token: await account.browsingToken())
            }
            .refreshable {
                if !mine { await store.search(search) }
                await memberships.loadMemberships(account: account)
                await street.load(token: await account.browsingToken())
            }
        }
    }

    private func open(_ group: HostingGroup) {
        // Or the keyboard would be back when they are.
        isTyping = false
        path.append(GroupRoute(id: group.id))
    }

    private func isMember(_ group: HostingGroup) -> Bool { hasMemberships && memberships.groups.contains { $0.id == group.id } }

    private var subtitle: String {
        if mine, account.user == nil { return "The groups you belong to." }
        let lit = groups.count { street.next[$0.id] != nil }
        switch lit {
        case 0: return mine ? "The groups you belong to." : "Every group has a house. Find yours."
        case 1: return "The lights are on at one house."
        default: return "The lights are on at \(lit) houses."
        }
    }

    @ViewBuilder private var list: some View {
        if (current.isLoading && current.groups.isEmpty) || (mine && !hasMemberships) {
            LoadingCards(label: "Loading groups…").padding(.top, 8)
        } else if current.loadFailed {
            PlazaMessage(title: "Couldn’t load groups", message: "Check your connection and try again.") {
                Button("Try loading groups again") {
                    if mine { retry = UUID() }
                    else { Task { await store.search(search) } }
                }
                .primaryAction()
            }
        } else if groups.isEmpty {
            if !mine || !search.isEmpty {
                PlazaMessage(title: "No groups found", message: search.isEmpty ? "Check back for new groups." : "Try a different name or clear your search.", showsScene: false) {}
            } else {
                PlazaMessage(title: "No groups yet", message: "Groups you join will appear here.", showsScene: false) {
                    Button("Explore groups") { mine = false }.primaryAction()
                }
            }
        } else {
            ForEach(groups) { group in
                Button { open(group) } label: {
                    GroupRow(group: group, isMember: isMember(group), next: street.next[group.id])
                }
                .buttonStyle(CardButtonStyle())
                .accessibilityIdentifier("group-\(group.id)")
                .padding(.bottom, 10)
            }
            if !mine && store.nextPage != nil {
                if store.isLoadingMore {
                    ProgressView("Loading more…").frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 8) {
                        if store.moreFailed { Text("Couldn’t load more groups.").type(.small).foregroundStyle(HuddlStyle.metadata) }
                        Button(store.moreFailed ? "Try loading more again" : "Load more groups") {
                            Task { await store.loadMore(account: account) }
                        }
                        .quietAction()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private struct RequestID: Equatable {
        let userID: String?
        let retry: UUID
        let memberships: UUID
    }

    private struct StreetID: Equatable { let userID: String?; let isReady: Bool; let blocks: UUID }

    private struct GroupRoute: Hashable {
        let id: String
    }
}

/// Everyone's groups, or yours.
private struct GroupScope: View {
    @Binding var mine: Bool
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            choice("All groups", false)
            choice("Your groups", true)
        }
        .padding(4)
        .background(HuddlStyle.inset, in: .capsule)
        // Only the pill slides. Two lists fading through each other read as neither.
        .animation(HuddlStyle.spring, value: mine)
        .sensoryFeedback(.selection, trigger: mine)
    }

    private func choice(_ title: String, _ value: Bool) -> some View {
        Button {
            mine = value
        } label: {
            Text(title)
                .type(.smallStrong)
                .foregroundStyle(mine == value ? HuddlStyle.ink : HuddlStyle.soft)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { if mine == value { Capsule().fill(HuddlStyle.picked).matchedGeometryEffect(id: "pill", in: pill) } }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mine == value ? .isSelected : [])
    }
}

private struct GroupRow: View {
    let group: HostingGroup
    let isMember: Bool
    let next: Huddl?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            if !typeSize.isAccessibilitySize {
                GroupTile(id: group.id, name: group.attributes.name, imageURL: group.imageURL, isLit: next != nil)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(group.attributes.name).type(.card).foregroundStyle(HuddlStyle.text)
                if let location = group.attributes.location, !location.isEmpty {
                    Text(location).type(.tiny).foregroundStyle(HuddlStyle.metadata)
                }
                if let next {
                    Text(next.isLive() ? "On now, until \(next.endClock)" : "Next: \(next.when())").type(.tinyStrong).foregroundStyle(HuddlStyle.soft)
                }
                if isMember {
                    TintPill(title: "Member", symbol: "checkmark", tint: HuddlStyle.success, fill: HuddlStyle.successSoft).padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .padding(.trailing, 4)
        .surfaceCard()
        .contentShape(.rect(cornerRadius: HuddlStyle.cardRadius))
        .accessibilityElement(children: .combine)
    }
}

#Preview { GroupsView(search: .constant("")) { _ in }.environment(AccountStore()) }
