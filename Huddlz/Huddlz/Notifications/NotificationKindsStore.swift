import Foundation
import Observation

/// Which kinds of notification the signed-in person gets, on every phone they use.
@Observable
final class NotificationKindsStore {
    private(set) var kinds: NotificationKinds?
    private(set) var loadFailed = false
    private(set) var saving: Set<String> = []
    private(set) var errorMessage: String?
    private var revision = UUID()

    func load(account: AccountStore) async {
        let request = UUID()
        revision = request
        kinds = nil
        loadFailed = false
        errorMessage = nil
        guard account.user != nil else { return }
        do {
            let result = try await account.notificationKinds()
            guard request == revision, !Task.isCancelled else { return }
            kinds = result
        } catch is CancellationError {
            return
        } catch {
            guard request == revision, !Task.isCancelled else { return }
            loadFailed = true
        }
    }

    /// Moves the switch at once, and moves it back if the server did not save it.
    func set(_ kind: NotificationKinds.Switch, enabled: Bool, account: AccountStore) async {
        guard !saving.contains(kind.key) else { return }
        let request = revision
        saving.insert(kind.key)
        errorMessage = nil
        show(kind.key, enabled: enabled)
        defer { saving.remove(kind.key) }
        do {
            try await account.setNotificationKind(kind.key, enabled: enabled)
        } catch {
            guard request == revision else { return }
            show(kind.key, enabled: !enabled)
            if case AccountError.unauthorized = error {
                errorMessage = ModerationStore.sessionExpired
            } else if !(error is CancellationError) {
                errorMessage = "Couldn’t save “\(kind.label)”. Please try again."
            }
        }
    }

    private func show(_ key: String, enabled: Bool) {
        guard let index = kinds?.switches.firstIndex(where: { $0.key == key }) else { return }
        kinds?.switches[index].enabled = enabled
    }
}
