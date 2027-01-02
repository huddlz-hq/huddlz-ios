import SwiftUI

struct GroupDetailView: View {
    let id: String
    @Environment(AccountStore.self) private var account
    @State private var store: GroupDetailStore
    @State private var membership: GroupMembershipStore
    @State private var reload = UUID()
    @State private var signingIn = false
    @State private var moreRequest: UUID?
    @State private var titleBottom = CGFloat.infinity
    @State private var scrolled: CGFloat = 0
    /// Counts joins made here, for the house to bounce.
    @State private var joins = 0

    init(id: String) {
        self.id = id
        _store = State(initialValue: GroupDetailStore(id: id))
        _membership = State(initialValue: GroupMembershipStore(groupID: id))
    }

    private var isYours: Bool { membership.state == .member || membership.state == .owner }

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                if let group {
                    VStack(spacing: 0) {
                        cover(group, height: screen.safeAreaInsets.top + min(250, screen.size.width * 0.5))
                        page(group)
                            .padding(.horizontal, 20)
                            .padding(.top, 22)
                            .padding(.bottom, 28)
                            .frame(maxWidth: 680, alignment: .leading)
                            .frame(maxWidth: .infinity)
                            .background(HuddlStyle.background, in: .rect(topLeadingRadius: 28, topTrailingRadius: 28))
                            .padding(.top, -28)
                    }
                    .coordinateSpace(.named("page"))
                } else if let errorMessage {
                    PlazaMessage(title: "Couldn’t load this group", message: errorMessage) {
                        Button("Try again") { reload = UUID() }.primaryAction()
                    }
                    .padding(.top, screen.safeAreaInsets.top + 60)
                } else {
                    ProgressView("Loading group…").frame(maxWidth: .infinity, minHeight: 400)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in scrolled = offset }
        .background { AmbientBackground() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            // As on the huddl page, the bar names the group only once the page's own title scrolls under it.
            ToolbarItem(placement: .principal) {
                if let group, titleBottom < scrolled {
                    Text(group.attributes.name).type(.strong).lineLimit(1).transition(.opacity)
                }
            }
        }
        .overlay(alignment: .top) { ClockGround(isShown: titleBottom < scrolled) }
        .scrollEdgeEffectHidden(titleBottom >= scrolled, for: .top)
        .tint(HuddlStyle.text)
        .animation(.easeInOut(duration: 0.2), value: titleBottom < scrolled)
        .moderation(of: .group(id), isShown: group != nil)
        .sensoryFeedback(.success, trigger: joins)
        .onChange(of: membership.state) { before, now in
            if before == .nonmember, now == .member { joins += 1 }
        }
        .sheet(isPresented: $signingIn) { AccountView() }
        .task(id: reload) { await load() }
        // A block or unblock, or signing in or out, changes which huddlz this person sees here.
        .onChange(of: Viewer(userID: account.user?.id, blocks: account.blockRevision, memberships: account.membershipRevision)) { before, now in
            let onlyJoined = before.userID == now.userID && before.blocks == now.blocks
            Task { await store.reloadHuddlz(token: await account.browsingToken(), keepsList: onlyJoined) }
        }
        .task(id: moreRequest) {
            if moreRequest != nil { await loadMore() }
        }
    }

    private func cover(_ group: HostingGroup, height: CGFloat) -> some View {
        GeometryReader { frame in
            let y = frame.frame(in: .scrollView).minY, pull = max(0, y)
            CoverArt(name: group.attributes.name, url: group.imageURL)
                .overlay(alignment: .top) { ClockShade(isCrowd: group.imageURL == nil).offset(y: max(0, -y)) }
                .frame(width: frame.size.width, height: height + pull)
                .clipped()
                .offset(y: -pull)
        }
        .frame(height: height)
    }

    private func page(_ group: HostingGroup) -> some View {
        // Not lazy, for the same reason as BandPage.
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .bottom, spacing: 14) {
                // The house stands on the edge of the page, like a picture propped on a shelf.
                house(group)
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.attributes.name)
                        .type(.title)
                        .foregroundStyle(HuddlStyle.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).maxY } action: { titleBottom = $0 - 90 }
                    if let location = group.attributes.location, !location.isEmpty {
                        Label(location, systemImage: "mappin.and.ellipse").type(.small).foregroundStyle(HuddlStyle.metadata)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            GroupMembershipView(group: group, membership: membership, showAccount: $signingIn)
            VStack(alignment: .leading, spacing: 8) {
                heading("About this group")
                Text(group.attributes.description ?? "The group hasn’t added a description yet.")
                    .type(.body)
                    .foregroundStyle(HuddlStyle.soft)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
            heading("Upcoming huddlz")
            if let huddlzError {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Couldn’t load upcoming huddlz.").type(.strong)
                    Text(huddlzError).type(.small).foregroundStyle(HuddlStyle.metadata)
                    Button("Try loading huddlz again") { reload = UUID() }.quietAction()
                }
            } else if !hasLoadedHuddlz {
                LoadingCards(label: "Loading huddlz…")
            } else if huddlz.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No upcoming huddlz").type(.strong).foregroundStyle(HuddlStyle.text)
                    Text("The cat’s asleep. Check back for the group’s next gathering.").type(.small).foregroundStyle(HuddlStyle.metadata)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard()
            }
            VStack(spacing: 10) {
                ForEach(huddlz) { huddl in
                    NavigationLink { HuddlDetailView(id: huddl.id, listed: huddl) } label: { HuddlCard(huddl: huddl, showsGroup: false) }
                        .buttonStyle(CardButtonStyle())
                        .accessibilityIdentifier("huddl-\(huddl.id)")
                }
            }
            if nextPage != nil {
                if isLoadingMore {
                    ProgressView("Loading more…").frame(maxWidth: .infinity)
                } else {
                    if moreError { Text("Couldn’t load more huddlz.").type(.small).foregroundStyle(HuddlStyle.metadata) }
                    Button(moreError ? "Try loading more again" : "Load more huddlz") { moreRequest = UUID() }
                        .quietAction()
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).type(.section).foregroundStyle(HuddlStyle.text).accessibilityAddTraits(.isHeader)
    }

    private func house(_ group: HostingGroup) -> some View {
        HouseView(groupID: group.id, isLit: !huddlz.isEmpty, isQuiet: hasLoadedHuddlz && huddlz.isEmpty, isYours: isYours)
            .frame(width: 104, height: 104 * 344 / 220)
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: joins) { house, squash in
                house.scaleEffect(squash, anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(CGSize(width: 1.06, height: 0.78), duration: 0.14)
                    SpringKeyframe(CGSize(width: 1, height: 1), duration: 0.7, spring: .bouncy(duration: 0.45, extraBounce: 0.25))
                }
            }
            .animation(HuddlStyle.spring, value: isYours)
            .padding(.top, -86)
            .padding(.leading, -6)
    }

    private var group: HostingGroup? { store.group }
    private var huddlz: [Huddl] { store.huddlz }
    private var hasLoadedHuddlz: Bool { store.hasLoadedHuddlz }
    private var huddlzError: String? { store.huddlzError }
    private var errorMessage: String? { store.errorMessage }
    private var nextPage: URL? { store.nextPage }
    private var isLoadingMore: Bool { store.isLoadingMore }
    private var moreError: Bool { store.moreError }

    private func load() async { await store.load(token: await account.browsingToken()) }
    private func loadMore() async { await store.loadMore() }

    private struct Viewer: Equatable {
        let userID: String?
        let blocks: UUID
        let memberships: UUID
    }
}
