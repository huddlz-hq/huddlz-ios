import SwiftUI
import Observation

/// A card that shows whether you are going, redrawn on its own when that changes.
struct SearchBadgeCard<Card: View>: View {
    let id: Huddl.ID
    let store: SearchBadgeStore
    @ViewBuilder let content: (AttendanceState?) -> Card
    @Environment(AccountStore.self) private var account

    var body: some View { content(store.attendance(for: id, userID: account.user?.id)) }
}

@MainActor
@Observable
final class DiscoveryScrollVisibility {
    private(set) var huddlIDs: Set<Huddl.ID> = []

    func setVisible(_ visible: Bool, for id: Huddl.ID) {
        if visible {
            if !huddlIDs.contains(id) { huddlIDs.insert(id) }
        } else if huddlIDs.contains(id) {
            huddlIDs.remove(id)
        }
    }

    func clear() {
        guard !huddlIDs.isEmpty else { return }
        huddlIDs = []
    }
}

struct SearchBadgeLoader: View {
    let store: SearchBadgeStore
    let visibility: DiscoveryScrollVisibility
    let refresh: UUID
    @Environment(AccountStore.self) private var account
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let huddlIDs = visibility.huddlIDs
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: RequestID(userID: account.user?.id, huddlIDs: huddlIDs, phase: phase, refresh: refresh, attendanceRevision: account.attendanceRevision)) {
                guard phase == .active, account.user != nil else { store.clear(); return }
                guard !huddlIDs.isEmpty else { return }
                // Combine visibility updates during scrolling into one request.
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                await store.load(huddlIDs: huddlIDs, account: account)
            }
    }

    private struct RequestID: Equatable {
        let userID: String?
        let huddlIDs: Set<String>
        let phase: ScenePhase
        let refresh: UUID
        let attendanceRevision: UUID
    }
}
