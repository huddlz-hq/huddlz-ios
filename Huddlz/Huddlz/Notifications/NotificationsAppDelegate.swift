import SwiftUI
import UserNotifications

/// Receives what iOS only tells an app delegate: this phone’s token, and which notification was tapped.
final class NotificationsAppDelegate: NSObject, UIApplicationDelegate {
    let notifications: PushNotificationStore

    override init() {
        #if DEBUG
        notifications = UITestPushSystem.storeIfRequested() ?? PushNotificationStore(system: ApplePushSystem())
        #else
        notifications = PushNotificationStore(system: ApplePushSystem())
        #endif
        super.init()
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Set before launch ends, or iOS drops the tap that opened the app.
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        notifications.received(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        notifications.registrationFailed()
    }
}

extension NotificationsAppDelegate: nonisolated UNUserNotificationCenterDelegate {
    /// Without this, iOS stays silent about a notification that arrives while the app is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let payload = response.notification.request.content.userInfo
        if let page = NotificationPage(payload: payload, website: ServerConfiguration.baseURL) {
            Task { @MainActor in notifications.open(page) }
        }
        completionHandler()
    }
}

struct ApplePushSystem: PushSystem {
    func permission() async -> PushPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .undecided
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async {
        // `permission()` reads the answer. Asking can only fail by leaving it undecided.
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func register() { UIApplication.shared.registerForRemoteNotifications() }
    func unregister() { UIApplication.shared.unregisterForRemoteNotifications() }
}

#if DEBUG
/// Stands in for Apple’s push service, which a test cannot count on. The permission question stays real.
final class UITestPushSystem: PushSystem {
    private weak var notifications: PushNotificationStore?
    private let system = ApplePushSystem()

    /// Each test keeps its own choices, as it keeps its own session.
    static func storeIfRequested() -> PushNotificationStore? {
        guard ServerConfiguration.usesTestFixtures else { return nil }
        let id = ProcessInfo.processInfo.environment["HUDDLZ_UI_SESSION_ID"] ?? UUID().uuidString
        let system = UITestPushSystem()
        let store = PushNotificationStore(system: system, defaults: UserDefaults(suiteName: "tests." + id) ?? .standard)
        system.notifications = store
        return store
    }

    func permission() async -> PushPermission { await system.permission() }
    func requestPermission() async { await system.requestPermission() }
    func register() { notifications?.received(deviceToken: Data(repeating: 0xab, count: 32)) }
    func unregister() {}
}
#endif

/// Closes a sheet when a tapped notification opens a page, which would otherwise wait behind it.
private struct ClosesForNotification: ViewModifier {
    @Environment(PushNotificationStore.self) private var notifications
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.onChange(of: notifications.tap) { dismiss() }
    }
}

extension View {
    func closesForNotification() -> some View { modifier(ClosesForNotification()) }
}
