import SwiftUI

/// Turns notifications on or off on this phone, and chooses which kinds to get.
struct NotificationSettingsView: View {
    @Environment(AccountStore.self) private var account
    @Environment(PushNotificationStore.self) private var notifications
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var store = NotificationKindsStore()
    @State private var retry = UUID()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SheetHeader(title: "Notifications", subtitle: "Hear about your huddlz on this \(UIDevice.current.localizedModel).") {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Close notifications")
                }
                mainSwitch
                if notifications.status == .on { kinds }
            }
            .padding(24)
            .padding(.top, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Opaque: this sheet stacks on the account sheet, whose rows must not show (or read) through it.
        .background(HuddlStyle.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task(id: Request(userID: account.user?.id, isOn: notifications.status == .on, retry: retry)) {
            // The choices show only while notifications are on, so a failure from before that would be old news.
            if notifications.status == .on { await store.load(account: account) }
        }
        .onChange(of: account.user == nil) { _, signedOut in if signedOut { dismiss() } }
        .closesForNotification()
    }

    private var mainSwitch: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { notifications.isChosen }, set: { turnOn in
                Task {
                    if turnOn {
                        await notifications.turnOn(account: account)
                    } else {
                        await notifications.turnOff(account: account)
                    }
                }
            })) {
                Text("Allow notifications").font(.headline)
            }
            .tint(HuddlStyle.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .surfaceCard()
            switch notifications.status {
            case .blocked:
                Text("iOS is blocking notifications for huddlz. Allow them in Settings to start getting them.")
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.bordered)
            case .failed:
                Text("Couldn’t finish turning on notifications. Check your connection and try again.")
                    .foregroundStyle(.secondary)
                Button("Try turning on notifications again") { notifications.refresh() }
                    .buttonStyle(.bordered)
            case .turningOn:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Turning on notifications…").foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            case .on, .off:
                EmptyView()
            }
        }
    }

    @ViewBuilder private var kinds: some View {
        if store.loadFailed {
            Text("Couldn’t load your notification choices.").foregroundStyle(.secondary)
            Button("Try loading your choices again") { retry = UUID() }.buttonStyle(.bordered)
        } else if let kinds = store.kinds {
            section("Notify me about", note: "These choices apply everywhere you use the app. Your emails don’t change.") {
                ForEach(kinds.switches) { kind in
                    if kind.id != kinds.switches.first?.id { Divider().padding(.horizontal, 16) }
                    Toggle(kind.label, isOn: Binding(get: { kind.enabled }, set: { enabled in
                        Task { await store.set(kind, enabled: enabled, account: account) }
                    }))
                    .tint(HuddlStyle.accent)
                    .disabled(store.saving.contains(kind.key))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(minHeight: 44)
                }
            }
            if let message = store.errorMessage { Text(message).foregroundStyle(.secondary) }
            section("Always sent", note: nil) {
                ForEach(kinds.alwaysSent) { kind in
                    if kind.id != kinds.alwaysSent.first?.id { Divider().padding(.horizontal, 16) }
                    Text(kind.label)
                        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
            }
        } else {
            ProgressView("Loading your choices…").frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    private func section(_ title: String, note: String?, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(.subheadline).foregroundStyle(.secondary) }
            VStack(spacing: 0) { rows() }.surfaceCard()
        }
    }

    private struct Request: Equatable {
        let userID: String?
        let isOn: Bool
        let retry: UUID
    }
}
