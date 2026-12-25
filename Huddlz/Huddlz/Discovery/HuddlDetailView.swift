import SwiftUI

struct HuddlDetailView: View {
    let id: Huddl.ID
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AccountStore.self) private var account
    @State private var store: HuddlDetailStore
    @State private var reload = UUID()
    @State private var titleBottom = CGFloat.infinity
    @State private var scrolled: CGFloat = 0
    @State private var addsToCalendar = false

    init(id: Huddl.ID) {
        self.id = id
        _store = State(initialValue: HuddlDetailStore(id: id))
    }

    private var huddl: Huddl? { store.huddl }
    private var errorMessage: String? { store.errorMessage }

    var body: some View {
        ScrollView {
            if let huddl {
                VStack(alignment: .leading, spacing: 0) {
                    cover(huddl)
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            EventTypePill(eventType: huddl.attributes.eventType)
                            Text(huddl.title)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).maxY } action: { titleBottom = $0 }
                        }
                        if huddl.attributes.status == "cancelled" {
                            notice("This huddl has been cancelled", symbol: "calendar.badge.exclamationmark",
                                   detail: huddl.attributes.cancellationReason)
                        } else if huddl.attributes.status == "completed" {
                            notice("This huddl has ended", symbol: "calendar.badge.checkmark", detail: nil)
                        }
                        whenAndWho(huddl)
                        if huddl.attributes.eventType != .virtual { location(huddl) }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("About this huddl").font(.title3.bold())
                            if let description = huddl.attributes.description, !description.isEmpty {
                                Text(description).textSelection(.enabled)
                            } else {
                                Text("The organizer hasn’t added a description yet.").foregroundStyle(HuddlStyle.metadata)
                            }
                        }
                        if huddl.attributes.eventType != .inPerson {
                            HuddlJoiningView(id: id)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                    // The content starts over the cover's fade, as on the canvas.
                    .padding(.top, -28)
                }
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
                .coordinateSpace(.named("page"))
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn’t load this huddl", systemImage: "calendar.badge.exclamationmark")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Try again") { reload = UUID() }.primaryAction()
                }
                .padding(20)
            } else {
                ProgressView("Loading huddl…").frame(maxWidth: .infinity, minHeight: 180)
            }
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in scrolled = offset }
        // The RSVP stays in reach however far people read.
        .safeAreaBar(edge: .bottom) {
            if let huddl {
                HuddlAttendanceView(id: id, lifecycleState: huddl.attributes.status, endsAt: huddl.attributes.endsAt)
                    .frame(maxWidth: 600)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
        .background { AmbientBackground() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(HuddlStyle.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        // Applied before the page's own toolbar so the More menu lands last, at the trailing edge.
        .moderation(of: .huddl(id), isShown: huddl != nil)
        .toolbar {
            // The page's own title names the huddl; the bar takes the name only once that title scrolls under it.
            ToolbarItem(placement: .principal) {
                if let huddl, titleBottom < scrolled {
                    Text(huddl.title)
                        .font(.headline)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            if let huddl {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Add to Calendar", systemImage: "calendar.badge.plus") { addsToCalendar = true }
                    if let url = huddl.webURL {
                        ShareLink(item: url, preview: SharePreview(huddl.title)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: titleBottom < scrolled)
        .sheet(isPresented: $addsToCalendar) {
            if let huddl { HuddlCalendarEditor(huddl: huddl).ignoresSafeArea().closesForNotification() }
        }
        .task(id: LoadKey(reload: reload, userID: account.user?.id)) { await load() }
    }

    /// The cover fades into whatever is behind it; on wide layouts it becomes a rounded band.
    private func cover(_ huddl: Huddl) -> some View {
        CoverArt(name: huddl.title, url: huddl.imageURL)
            .aspectRatio(16 / 9, contentMode: .fit)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 110)
                }
            }
            .clipShape(.rect(cornerRadius: horizontalSizeClass == .regular ? 24 : 0))
            .padding(.top, horizontalSizeClass == .regular ? 20 : 0)
    }

    private func notice(_ title: String, symbol: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(HuddlStyle.hybrid)
            if let detail { Text(detail).foregroundStyle(HuddlStyle.metadata) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
    }

    /// The hosting group, when known, above the day and time range in the event's zone.
    private func whenAndWho(_ huddl: Huddl) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let hostName = huddl.hostName, let host = huddl.relationships?.group?.data, host.type == "group" {
                NavigationLink {
                    GroupDetailView(id: host.id)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "person.2.fill")
                            .foregroundStyle(HuddlStyle.accent)
                            .frame(width: 40, height: 40)
                            .background(HuddlStyle.accent.opacity(0.12), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hosted by").font(.footnote).foregroundStyle(HuddlStyle.metadata)
                            Text(hostName).font(.headline)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View group: \(hostName)")
                Divider().padding(.horizontal, 16)
            }
            HStack(spacing: 12) {
                DateStamp(date: huddl.attributes.startsAt, timeZone: huddl.timeZone)
                VStack(alignment: .leading, spacing: 2) {
                    Text(huddl.dayTitle).font(.headline)
                    Text(huddl.timeRange).font(.subheadline).foregroundStyle(HuddlStyle.metadata)
                    if let zoneName = huddl.zoneName {
                        Text(zoneName).font(.caption).foregroundStyle(HuddlStyle.metadata)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .surfaceCard()
    }

    @ViewBuilder private func location(_ huddl: Huddl) -> some View {
        if let address = huddl.mapAddress {
            HuddlLocationView(address: address).id(address)
        } else {
            Label(huddl.location, systemImage: "mappin.and.ellipse")
                .font(.headline)
                .foregroundStyle(huddl.attributes.eventType.tint)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard()
        }
    }

    private func load() async {
        await store.load(token: await account.browsingToken())
    }

    private struct LoadKey: Equatable {
        let reload: UUID
        let userID: String?
    }
}
