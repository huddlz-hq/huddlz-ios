import SwiftUI

struct GroupsView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AccountStore.self) private var account
    @State private var store = GroupsStore()
    @State private var retry = UUID()
    @State private var isShowingAccount = false
    @State private var exploring = false
    @State private var search = ""
    @FocusState private var searching: Bool

    private var isPublic: Bool { account.user == nil || exploring }
    private var showsCurrentList: Bool { store.loadedUserID == (isPublic ? nil : account.user?.id) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    BrandHeader { isShowingAccount = true }
                    Text("Groups")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    if account.user != nil {
                        Picker("Groups", selection: $exploring) {
                            Text("Your groups").tag(false)
                            Text("Explore").tag(true)
                        }
                        .pickerStyle(.segmented)
                    } else {
                        ViewThatFits {
                            HStack { signInPrompt }.fixedSize(horizontal: false, vertical: true)
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Sign in to see your groups").foregroundStyle(.secondary)
                                signInButton
                            }
                        }
                    }
                    if isPublic { searchField }
                    list
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background { AmbientBackground() }
            .toolbar(horizontalSizeClass == .compact ? .hidden : .automatic, for: .navigationBar)
            .navigationTitle(horizontalSizeClass == .compact ? "Groups" : "")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.immediately)
            .navigationDestination(for: GroupRoute.self) { route in GroupDetailView(id: route.id) }
            .task(id: RequestID(userID: account.user?.id, retry: retry, exploring: isPublic,
                                text: search, memberships: account.membershipRevision)) {
                if isPublic {
                    if !search.isEmpty {
                        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                    }
                    await store.search(search)
                } else {
                    await store.load(account: account)
                }
            }
            .refreshable {
                if isPublic { await store.search(search) }
                else { await store.load(account: account) }
            }
        }
        .sheet(isPresented: $isShowingAccount) { AccountView() }
    }

    @ViewBuilder private var signInPrompt: some View {
        Text("Sign in to see your groups").foregroundStyle(.secondary).fixedSize(horizontal: true, vertical: false)
        Spacer(minLength: 8)
        signInButton
    }

    private var signInButton: some View {
        Button("Sign in") { isShowingAccount = true }.buttonStyle(.glass).fixedSize()
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search groups", text: $search)
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = ""; searching = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Clear group search")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 50)
        .surfaceCard()
    }

    @ViewBuilder private var list: some View {
        if store.isLoading || !showsCurrentList {
            ProgressView("Loading groups…")
                .frame(maxWidth: .infinity, minHeight: 180)
        } else if store.loadFailed {
            ContentUnavailableView {
                Label("Couldn’t load groups", systemImage: "person.2.slash")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button("Try loading groups again") { retry = UUID() }
                    .primaryAction()
            }
        } else if store.groups.isEmpty {
            if isPublic {
                ContentUnavailableView("No groups found", systemImage: "magnifyingglass",
                    description: Text(search.isEmpty ? "Check back for new groups." : "Try a different name or clear your search."))
            } else {
                ContentUnavailableView {
                    Label("No groups yet", systemImage: "person.2")
                } description: {
                    Text("Groups you join will appear here.")
                } actions: {
                    Button("Explore groups") { exploring = true }.primaryAction().controlSize(.large)
                }
            }
        } else {
            VStack(spacing: 0) {
                ForEach(Array(store.groups.enumerated()), id: \.element.id) { index, group in
                    if index > 0 { Divider().padding(.horizontal, 16) }
                    NavigationLink(value: GroupRoute(id: group.id)) { GroupRow(group: group) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("group-\(group.id)")
                }
            }
            .surfaceCard()
            if store.nextPage != nil {
                if store.isLoadingMore {
                    ProgressView("Loading more…").frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 8) {
                        if store.moreFailed { Text("Couldn’t load more groups.").foregroundStyle(.secondary) }
                        Button(store.moreFailed ? "Try loading more again" : "Load more groups") {
                            Task { await store.loadMore(account: account) }
                        }
                        .buttonStyle(.glass)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private struct RequestID: Equatable {
        let userID: String?
        let retry: UUID
        let exploring: Bool
        let text: String
        let memberships: UUID
    }

    private struct GroupRoute: Hashable {
        let id: String
    }
}

private struct GroupRow: View {
    let group: HostingGroup

    var body: some View {
        HStack(spacing: 12) {
            GroupTile(name: group.attributes.name, imageURL: group.imageURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(group.attributes.name).font(.headline)
                if let location = group.attributes.location, !location.isEmpty {
                    Text(location)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview { GroupsView().environment(AccountStore()) }
