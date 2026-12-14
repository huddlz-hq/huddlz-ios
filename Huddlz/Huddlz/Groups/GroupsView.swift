import SwiftUI

struct GroupsView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AccountStore.self) private var account
    @State private var store = GroupsStore()
    @State private var retry = UUID()
    @State private var isShowingAccount = false
    @State private var mine = false
    @Binding var search: String
    let searchHuddlz: (String) -> Void
    @State private var memberships = GroupsStore()

    private var current: GroupsStore { mine ? memberships : store }
    private var groups: [HostingGroup] { mine ? memberships.matching(search) : store.groups }
    private var hasMemberships: Bool { account.user != nil && memberships.loadedUserID == account.user?.id }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    BrowseHeader(title: "Groups", prompt: "Search groups", text: $search,
                                 openAccount: { isShowingAccount = true }) {
                        Picker("Groups", selection: $mine) {
                            Text("All groups").tag(false)
                            Text("Your groups").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(minHeight: 44)
                    }
                    RelatedSearch(destination: "huddlz", text: search, perform: searchHuddlz)
                    if mine {
                        SignedInContent(title: "Sign in to see your groups", symbol: "person.2",
                                        description: "Groups you join will appear here.") { list }
                    } else {
                        list
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.hard, for: .bottom)
            .background { AmbientBackground() }
            .toolbar(horizontalSizeClass == .compact ? .hidden : .automatic, for: .navigationBar)
            .navigationTitle(horizontalSizeClass == .compact ? "Groups" : "")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.immediately)
            .navigationDestination(for: GroupRoute.self) { route in GroupDetailView(id: route.id) }
            .task(id: mine ? nil : search) {
                guard !mine else { return }
                if !search.isEmpty {
                    do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                }
                await store.search(search)
            }
            .task(id: RequestID(userID: account.user?.id, retry: retry, memberships: account.membershipRevision)) {
                await memberships.loadMemberships(account: account)
            }
            .refreshable {
                if !mine { await store.search(search) }
                await memberships.loadMemberships(account: account)
            }
        }
        .sheet(isPresented: $isShowingAccount) { AccountView() }
    }

    @ViewBuilder private var list: some View {
        if current.isLoading || (mine && !hasMemberships) {
            ProgressView("Loading groups…")
                .frame(maxWidth: .infinity, minHeight: 180)
        } else if current.loadFailed {
            ContentUnavailableView {
                Label("Couldn’t load groups", systemImage: "person.2.slash")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button("Try loading groups again") {
                    if mine { retry = UUID() }
                    else { Task { await store.search(search) } }
                }
                .primaryAction()
            }
        } else if groups.isEmpty {
            if !mine || !search.isEmpty {
                ContentUnavailableView("No groups found", systemImage: "magnifyingglass",
                    description: Text(search.isEmpty ? "Check back for new groups." : "Try a different name or clear your search."))
            } else {
                ContentUnavailableView {
                    Label("No groups yet", systemImage: "person.2")
                } description: {
                    Text("Groups you join will appear here.")
                } actions: {
                    Button("Explore groups") { mine = false }.primaryAction().controlSize(.large)
                }
            }
        } else {
            ForEach(groups) { group in
                NavigationLink(value: GroupRoute(id: group.id)) {
                    GroupRow(group: group, isMember: hasMemberships && memberships.groups.contains { $0.id == group.id })
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("group-\(group.id)")
            }
            if !mine && store.nextPage != nil {
                if store.isLoadingMore {
                    ProgressView("Loading more…").frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 8) {
                        if store.moreFailed { Text("Couldn’t load more groups.").foregroundStyle(HuddlStyle.metadata) }
                        Button(store.moreFailed ? "Try loading more again" : "Load more groups") {
                            Task { await store.loadMore(account: account) }
                        }
                        .buttonStyle(.bordered)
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

    private struct GroupRoute: Hashable {
        let id: String
    }
}

private struct GroupRow: View {
    let group: HostingGroup
    let isMember: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            if !typeSize.isAccessibilitySize {
                GroupTile(name: group.attributes.name, imageURL: group.imageURL)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(group.attributes.name).font(.system(.headline, design: .rounded, weight: .bold))
                if let location = group.attributes.location, !location.isEmpty {
                    Text(location)
                        .font(.subheadline)
                        .foregroundStyle(HuddlStyle.metadata)
                }
                if isMember {
                    Label("Member", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold)).foregroundStyle(HuddlStyle.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(.quaternary).frame(height: 0.5)
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : 88)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview { GroupsView(search: .constant("")) { _ in }.environment(AccountStore()) }
