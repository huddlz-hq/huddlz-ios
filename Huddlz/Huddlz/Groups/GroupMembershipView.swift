import SwiftUI

struct GroupMembershipView: View {
    let group: HostingGroup
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var membership: GroupMembershipStore
    @Binding var showAccount: Bool
    @State private var confirmLeave = false

    init(group: HostingGroup, showAccount: Binding<Bool>) {
        _showAccount = showAccount
        self.group = group
        _membership = State(initialValue: GroupMembershipStore(groupID: group.id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch membership.state {
            case .visitor, .nonmember:
                if group.attributes.isPublic == true {
                    Button {
                        if account.user == nil { showAccount = true }
                        else { Task { await membership.join(account: account) } }
                    } label: {
                        Label(account.user == nil ? "Sign in to join" : "Join group", systemImage: "person.badge.plus")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .primaryAction()
                }
            case .owner:
                Label("You own this group", systemImage: "person.crop.circle.badge.checkmark")
            case .member:
                ViewThatFits {
                    HStack { memberLabel.fixedSize(); Spacer(); leaveButton.fixedSize() }
                    VStack(alignment: .leading, spacing: 8) { memberLabel; leaveButton }
                }
            case .checking:
                ProgressView("Checking membership…")
            case .unavailable:
                Text("Couldn’t check your membership.").foregroundStyle(.secondary)
                Button("Try again") { Task { await membership.load(account: account) } }.buttonStyle(.bordered)
            }
            if membership.isChanging { ProgressView("Updating membership…") }
            if let message = membership.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .disabled(membership.isChanging)
        .task { await membership.load(account: account) }
    }

    private var memberLabel: some View {
        Label("You’re a member", systemImage: "checkmark.circle.fill")
            .foregroundStyle(HuddlStyle.accent)
    }

    private var leaveButton: some View {
        Button("Leave group") { confirmLeave = true }
            .buttonStyle(.bordered)
            .confirmationDialog("Leave \(group.attributes.name)?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Leave group", role: .destructive) {
                    Task {
                        await membership.leave(account: account)
                        if membership.state == .nonmember, group.attributes.isPublic != true { dismiss() }
                    }
                }
            } message: {
                Text("You’ll give up your spots and waitlist places in members-only huddlz.")
            }
    }
}
