import SwiftUI

struct GroupMembershipView: View {
    let group: HostingGroup
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    let membership: GroupMembershipStore
    @Binding var showAccount: Bool
    @State private var confirmLeave = false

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
                            .frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                }
            case .owner:
                Label("You own this group", systemImage: "key.fill").type(.strong).foregroundStyle(HuddlStyle.text)
            case .member:
                ViewThatFits {
                    HStack { memberLabel.fixedSize(); Spacer(); leaveButton.fixedSize() }
                    VStack(alignment: .leading, spacing: 8) { memberLabel; leaveButton }
                }
            case .checking:
                ProgressView("Checking membership…")
            case .unavailable:
                Text("Couldn’t check your membership.").foregroundStyle(HuddlStyle.metadata)
                Button("Try again") { Task { await membership.load(account: account) } }.quietAction()
            }
            if membership.isChanging { ProgressView("Updating membership…") }
            if let message = membership.errorMessage {
                ProblemText(message)
            }
        }
        .disabled(membership.isChanging)
        .task(id: account.user?.id) { await membership.load(account: account) }
    }

    private var memberLabel: some View {
        Label("You’re a member", systemImage: "checkmark.circle.fill")
            .type(.strong)
            .foregroundStyle(HuddlStyle.success)
    }

    private var leaveButton: some View {
        Button("Leave group") { confirmLeave = true }
            .quietAction()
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
