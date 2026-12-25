import SwiftUI

struct AgendaView: View {
    /// The page a tapped notification is about, shown over the agenda.
    @Binding var notificationPage: NotificationPage?
    var explore: () -> Void = {}
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AccountStore.self) private var account
    @State private var store = AgendaStore()
    @State private var retry = UUID()
    @State private var isShowingAccount = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    PageHeader(title: "Agenda") { isShowingAccount = true }
                    if account.user != nil, !store.days.isEmpty {
                        Text(subtitle).foregroundStyle(HuddlStyle.metadata)
                    }
                    SignedInContent(title: "Sign in to see your agenda", symbol: "calendar",
                                    description: "When you RSVP to a huddl, it shows up here.") {
                        VStack(alignment: .leading, spacing: 20) { list }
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
            .navigationTitle(horizontalSizeClass == .compact ? "Agenda" : "")
            .navigationBarTitleDisplayMode(.inline)
            // RSVP changes anywhere in the app bump the account's attendance revision.
            .task(id: RequestID(userID: account.user?.id, retry: retry, attendanceRevision: account.attendanceRevision)) {
                await store.load(account: account)
            }
            .navigationDestination(item: $notificationPage) { page in
                switch page {
                case .huddl(let id): HuddlDetailView(id: id)
                case .group(let id): GroupDetailView(id: id)
                case .website: EmptyView()
                }
            }
        }
        .sheet(isPresented: $isShowingAccount) { AccountView() }
    }

    /// Counts the loaded huddlz; otherwise says what the tab holds.
    private var subtitle: String {
        let count = store.days.reduce(0) { $0 + $1.entries.count }
        guard account.user != nil, store.loadedUserID != nil, count > 0 else {
            return "Your RSVPs and waitlists, by date."
        }
        if count == 1 { return "One huddl coming up." }
        let number = count < 10 ? Self.spelledOut.string(from: count as NSNumber) ?? "\(count)" : count.formatted()
        return "\(number.prefix(1).uppercased())\(number.dropFirst()) huddlz coming up."
    }

    private static let spelledOut: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        return formatter
    }()

    @ViewBuilder private var list: some View {
        if store.isLoading {
            ProgressView("Loading your agenda…")
                .frame(maxWidth: .infinity, minHeight: 180)
        } else if store.loadFailed {
            ContentUnavailableView {
                Label("Couldn’t load your agenda", systemImage: "calendar.badge.exclamationmark")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button("Try loading your agenda again") { retry = UUID() }
                    .primaryAction()
            }
        } else if store.loadedUserID != nil, store.days.isEmpty {
            ContentUnavailableView {
                Label("Nothing on your agenda", systemImage: "calendar")
            } description: {
                Text("When you RSVP or join a waitlist, the huddl will appear here.")
            } actions: {
                Button("Explore huddlz", action: explore).primaryAction().controlSize(.large)
            }
        } else {
            ForEach(store.days) { day in
                daySection(day)
            }
        }
    }

    private func daySection(_ day: AgendaDay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.title)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            ForEach(day.entries) { entry in
                NavigationLink { HuddlDetailView(id: entry.id) } label: {
                    HuddlCard(huddl: entry.huddl, attendance: entry.attendance, showsDate: false)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("agenda-\(entry.id)")
            }
        }
    }

    private struct RequestID: Equatable {
        let userID: String?
        let retry: UUID
        let attendanceRevision: UUID
    }
}

#Preview {
    AgendaView(notificationPage: .constant(nil))
        .environment(AccountStore())
        .environment(PushNotificationStore(system: ApplePushSystem()))
}
