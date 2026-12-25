import SwiftUI

enum AppTab: String {
    case agenda, groups, discover
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(PushNotificationStore.self) private var notifications
    @State private var account = AccountStore()
    @SceneStorage("selectedTab") private var selectedTab = AppTab.discover

    @State private var huddlSearch = ""
    @State private var groupSearch = ""
    @State private var discoverRoot = UUID()
    @State private var groupsRoot = UUID()
    @State private var agendaRoot = UUID()
    @State private var notificationPage: NotificationPage?

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Discover", systemImage: "safari", value: .discover) {
                DiscoveryView(searchText: $huddlSearch, root: discoverRoot) { term in
                    groupSearch = term
                    groupsRoot = UUID()
                    selectedTab = .groups
                }
            }
            Tab("Agenda", systemImage: "calendar", value: .agenda) {
                AgendaView(notificationPage: $notificationPage) {
                    discoverRoot = UUID()
                    selectedTab = .discover
                }
                .id(agendaRoot)
            }
            Tab("Groups", systemImage: "person.2", value: .groups) {
                GroupsView(search: $groupSearch) { term in
                    huddlSearch = term
                    discoverRoot = UUID()
                    selectedTab = .discover
                }
                .id(groupsRoot)
            }
        }
        .tint(HuddlStyle.accent)
        .environment(account)
        .task { await account.restore() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            // Permission may have changed in Settings.
            notifications.refresh()
            Task { await account.restore() }
        }
        .task(id: notifications.request(for: account)) { await notifications.sync(account: account) }
        // Also when the tap launched the app, before this view existed.
        .onChange(of: notifications.tap, initial: true) { _, tap in
            if let tap { open(tap.page) }
        }
    }

    /// Opens a notification’s page on top of the agenda, wherever the person was.
    private func open(_ page: NotificationPage) {
        if case .website(let url) = page {
            openURL(url)
            return
        }
        agendaRoot = UUID()
        notificationPage = page
        selectedTab = .agenda
    }
}

#Preview("Light") { ContentView().environment(PushNotificationStore(system: ApplePushSystem())).preferredColorScheme(.light) }
#Preview("Dark") { ContentView().environment(PushNotificationStore(system: ApplePushSystem())).preferredColorScheme(.dark) }
