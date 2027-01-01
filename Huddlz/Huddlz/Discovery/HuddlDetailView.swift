import SwiftUI

struct HuddlDetailView: View {
    let id: Huddl.ID
    @Environment(AccountStore.self) private var account
    @State private var store: HuddlDetailStore
    @State private var attendance = HuddlAttendanceStore()
    @State private var attendees = AttendeesStore()
    @State private var reload = UUID()
    @State private var titleBottom = CGFloat.infinity
    @State private var scrolled: CGFloat = 0
    @State private var addsToCalendar = false
    @State private var celebrates = false
    @State private var hasCelebrated = false

    /// Pass the huddl from the list, and the page opens with what the card already knew.
    init(id: Huddl.ID, listed: Huddl? = nil) {
        self.id = id
        _store = State(initialValue: HuddlDetailStore(id: id, listed: listed))
    }

    private var isGoing: Bool { attendance.attendance == .confirmed }

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                if let huddl = store.huddl {
                    VStack(spacing: 0) {
                        top(huddl, height: screen.safeAreaInsets.top + min(300, screen.size.width * 0.62))
                        page(huddl)
                            .padding(.horizontal, 20)
                            .padding(.top, 24)
                            .padding(.bottom, 28)
                            .frame(maxWidth: 680, alignment: .leading)
                            .frame(maxWidth: .infinity)
                            .background(HuddlStyle.background, in: .rect(topLeadingRadius: 28, topTrailingRadius: 28))
                            .padding(.top, -28)
                    }
                    .coordinateSpace(.named("page"))
                } else if let errorMessage = store.errorMessage {
                    PlazaMessage(title: "Couldn’t load this huddl", message: errorMessage) {
                        Button("Try again") { reload = UUID() }.primaryAction()
                    }
                    .padding(.top, screen.safeAreaInsets.top + 60)
                } else {
                    ProgressView("Loading huddl…").frame(maxWidth: .infinity, minHeight: 400)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in scrolled = offset }
        // The RSVP stays in reach however far people read.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let huddl = store.huddl {
                HuddlAttendanceView(id: id, title: huddl.title, lifecycleState: huddl.attributes.status, endsAt: huddl.attributes.endsAt, status: attendance, celebrate: celebrate)
                    .frame(maxWidth: 600)
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity)
                    // The page fades out under the bar. The system's own bar turns dark over black buttons.
                    .background {
                        LinearGradient(colors: [HuddlStyle.background.opacity(0), HuddlStyle.background.opacity(0.94)], startPoint: .top, endPoint: .center)
                            .padding(.top, -20)
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                    }
            }
        }
        .background { AmbientBackground() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        // The RSVP takes the tabs' place.
        .toolbar(.hidden, for: .tabBar)
        .accessibilityHidden(celebrates)
        // Applied before the page's own toolbar so the More menu lands last, at the trailing edge.
        .moderation(of: .huddl(id), isShown: store.huddl != nil)
        .toolbar {
            // The page's own title names the huddl; the bar takes the name only once that title scrolls under it.
            ToolbarItem(placement: .principal) {
                if let huddl = store.huddl, titleBottom < scrolled {
                    Text(huddl.title).type(.strong).lineLimit(1).transition(.opacity)
                }
            }
            if let huddl = store.huddl {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Add to Calendar", systemImage: "calendar.badge.plus") { addsToCalendar = true }
                    if let url = huddl.webURL {
                        ShareLink(item: url, preview: SharePreview(huddl.title, image: Image(.mark))) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .overlay(alignment: .top) { ClockGround(isShown: titleBottom < scrolled) }
        // A fade under the bar would fog the cover, so it waits until words scroll there.
        .scrollEdgeEffectHidden(titleBottom >= scrolled, for: .top)
        .tint(HuddlStyle.text)
        .animation(.easeInOut(duration: 0.2), value: titleBottom < scrolled)
        .sheet(isPresented: $addsToCalendar) {
            if let huddl = store.huddl { HuddlCalendarEditor(huddl: huddl).ignoresSafeArea() }
        }
        .fullScreenCover(isPresented: $celebrates) {
            if let huddl = store.huddl { GoingCelebration(huddl: huddl) { celebrates = false } }
        }
        .task(id: LoadKey(reload: reload, userID: account.user?.id)) { await store.load(token: await account.browsingToken()) }
        .task(id: PeopleKey(userID: account.user?.id, isGoing: isGoing)) {
            guard isGoing else { return }
            await attendees.load(huddlID: id, account: account)
        }
    }

    private func celebrate() {
        // Once is a party. Changing your mind back only puts you in the crowd above.
        guard !hasCelebrated else { return }
        hasCelebrated = true
        // The plaza makes its own entrance.
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { celebrates = true }
    }

    /// The cover stretches when you pull it. A huddl without one gets the live crowd instead.
    private func top(_ huddl: Huddl, height: CGFloat) -> some View {
        GeometryReader { frame in
            let y = frame.frame(in: .scrollView).minY, pull = max(0, y)
            Group {
                if huddl.imageURL != nil {
                    CoverArt(name: huddl.title, url: huddl.imageURL, group: huddl.hostName ?? "").overlay(alignment: .top) { ClockShade().offset(y: max(0, -y)) }
                } else {
                    HuddlScene(huddl: huddl, isGoing: isGoing, clear: EdgeInsets(top: 104, leading: 8, bottom: 34, trailing: 8))
                        // The crowd keeps clear of the clock until the page scrolls up under it.
                        .overlay(alignment: .top) { ClockShade(isCrowd: true, isLive: true).offset(y: max(0, -y)).opacity(min(1, max(0, -y / 30))) }
                        .clipped()
                }
            }
            .frame(width: frame.size.width, height: height + (huddl.imageURL == nil ? 0 : pull))
            .offset(y: huddl.imageURL == nil ? 0 : -pull)
        }
        .frame(height: height)
        .background(HuddlStyle.ground)
    }

    private func page(_ huddl: Huddl) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if huddl.isLive() { LivePill() }
                    EventTypePill(eventType: huddl.attributes.eventType)
                }
                Text(huddl.title)
                    .type(.title)
                    .foregroundStyle(HuddlStyle.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).maxY } action: { titleBottom = $0 - 90 }
            }
            if huddl.attributes.status == "cancelled" {
                notice("This huddl has been cancelled", symbol: "calendar.badge.exclamationmark", detail: huddl.attributes.cancellationReason)
            } else if huddl.attributes.status == "completed" {
                notice("This huddl has ended", symbol: "calendar.badge.checkmark", detail: nil)
            }
            VStack(spacing: 12) {
                whenAndWho(huddl)
                if huddl.attributes.eventType != .virtual { location(huddl) }
            }
            if huddl.attributes.eventType != .inPerson { HuddlJoiningView(id: id, attendance: attendance.attendance) }
            section("About this huddl") {
                Text(huddl.attributes.description ?? "No description has been added yet.")
                    .type(.body)
                    .foregroundStyle(HuddlStyle.soft)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
            HuddlUpdatesView(id: id)
            WhoIsGoing(huddl: huddl, attendees: attendees, isGoing: isGoing, isWaiting: attendance.attendance == .waitlisted, showsScene: huddl.imageURL != nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).type(.section).foregroundStyle(HuddlStyle.text).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func notice(_ title: String, symbol: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).type(.strong)
            if let detail { Text(detail).type(.body) }
        }
        .foregroundStyle(HuddlStyle.hybrid)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddlStyle.hybridSoft, in: .rect(cornerRadius: HuddlStyle.cardRadius))
    }

    /// The day and hours in the huddl's zone, above the group that hosts it.
    private func whenAndWho(_ huddl: Huddl) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                DateStamp(date: huddl.attributes.startsAt, timeZone: huddl.timeZone)
                VStack(alignment: .leading, spacing: 2) {
                    Text(huddl.dayTitle).type(.strong).foregroundStyle(HuddlStyle.text)
                    Text(huddl.timeRange).type(.small).foregroundStyle(HuddlStyle.soft)
                    if let zoneName = huddl.zoneName {
                        Text(zoneName).type(.tiny).foregroundStyle(HuddlStyle.metadata)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let hostName = huddl.hostName, let host = huddl.relationships?.group?.data, host.type == "group" {
                HuddlStyle.line.frame(height: 1).padding(.leading, 82)
                NavigationLink {
                    GroupDetailView(id: host.id)
                } label: {
                    HStack(spacing: 14) {
                        HouseView(groupID: host.id, isLit: true, showsTree: false).frame(width: 54, height: 58)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hosted by").type(.tiny).foregroundStyle(HuddlStyle.metadata)
                            Text(hostName).type(.strong).foregroundStyle(HuddlStyle.text)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(HuddlStyle.metadata)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .contentShape(.rect)
                }
                .buttonStyle(CardButtonStyle())
                .accessibilityLabel("View group: \(hostName)")
            }
        }
        .surfaceCard()
    }

    @ViewBuilder private func location(_ huddl: Huddl) -> some View {
        if let address = huddl.mapAddress {
            HuddlLocationView(address: address).id(address)
        } else {
            Label(huddl.location, systemImage: "mappin.and.ellipse")
                .type(.strong)
                .foregroundStyle(HuddlStyle.text)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard()
        }
    }

    private struct LoadKey: Equatable { let reload: UUID; let userID: String? }
    private struct PeopleKey: Equatable { let userID: String?; let isGoing: Bool }
}

/// The crowd, and their names once you are one of them.
private struct WhoIsGoing: View {
    let huddl: Huddl
    let attendees: AttendeesStore
    let isGoing: Bool
    let isWaiting: Bool
    let showsScene: Bool
    @State private var showsEveryone = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Who’s going").type(.section).foregroundStyle(HuddlStyle.text).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                if showsScene {
                    HuddlScene(huddl: huddl, isGoing: isGoing, clear: EdgeInsets(top: 14, leading: 10, bottom: 14, trailing: 10)).frame(height: 230)
                }
                HStack(spacing: 12) {
                    if isGoing, let summary = attendees.summary {
                        HStack(spacing: -8) {
                            ForEach(attendees.people.prefix(4)) { person in
                                PersonAvatar(name: person.name, url: person.pictureURL, size: 38)
                                    .overlay { Circle().strokeBorder(HuddlStyle.surface, lineWidth: 2.5) }
                            }
                        }
                        Text(summary).type(.smallStrong).foregroundStyle(HuddlStyle.text)
                        Spacer(minLength: 0)
                        if attendees.people.count > 4 {
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(HuddlStyle.metadata).accessibilityHidden(true)
                        }
                    } else {
                        Image(systemName: isGoing ? "person.2.fill" : "eye.slash.fill").foregroundStyle(HuddlStyle.metadata).accessibilityHidden(true)
                        Text(isGoing ? "You’re in. Names show up here as people RSVP." : isWaiting ? "You’ll see who’s going once you have a spot." : "RSVP to see who’s going.").type(.small).foregroundStyle(HuddlStyle.soft)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { if isGoing, attendees.people.count > 4 { showsEveryone = true } }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isGoing && attendees.people.count > 4 ? .isButton : [])
            }
            .surfaceCard()
        }
        .sheet(isPresented: $showsEveryone) { everyone }
    }

    private var everyone: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Who’s going", subtitle: "Only people who are going can see this.") {
                    CloseButton(label: "Close who’s going") { showsEveryone = false }
                }
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(attendees.people) { person in
                        HStack(spacing: 14) {
                            PersonAvatar(name: person.name, url: person.pictureURL, size: 46)
                            Text(person.name).type(.strong).foregroundStyle(HuddlStyle.text)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(24)
            .padding(.top, 8)
        }
        .presentationBackground(HuddlStyle.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Notes from the organizers, when there are any. A failed load stays quiet: the page stands without them.
private struct HuddlUpdatesView: View {
    let id: Huddl.ID
    @Environment(AccountStore.self) private var account
    @State private var updates: [HuddlUpdate] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !updates.isEmpty {
                Text("From the organizers").type(.section).foregroundStyle(HuddlStyle.text).accessibilityAddTraits(.isHeader)
                ForEach(updates) { update in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(update.attributes.authorName ?? "Organizer") · \(update.attributes.sentAt.formatted(.relative(presentation: .named)))")
                            .type(.tinyStrong).foregroundStyle(HuddlStyle.metadata)
                        Text(update.attributes.body).type(.body).foregroundStyle(HuddlStyle.text).textSelection(.enabled)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard()
                }
            }
        }
        .task(id: account.user?.id) {
            updates = (try? await DiscoveryClient().updates(id: id, token: await account.browsingToken())) ?? updates
        }
    }
}
