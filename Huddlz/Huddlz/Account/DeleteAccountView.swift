import SwiftUI

struct DeleteAccountView: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var iconWidth: CGFloat = 20
    @State private var password = ""
    @State private var errorMessage: String?
    @FocusState private var isPasswordFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SheetHeader(title: "Delete your account?", subtitle: "This can’t be undone.") {
                    EmptyView()
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Self.consequences, id: \.text) { one in
                        Label { Text(one.text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: one.symbol).foregroundStyle(HuddlStyle.text) }
                            .type(.small)
                            .foregroundStyle(HuddlStyle.soft)
                            .labelReservedIconWidth(iconWidth)
                    }
                }
                FormField("Password") {
                    SecureField("Password", text: $password, prompt: Text(verbatim: ""))
                        .accessibilityLabel("Password")
                        .textContentType(.password)
                        .focused($isPasswordFocused)
                        // Return only puts the keyboard away. Deleting takes a tap on the button that says so.
                        .submitLabel(.done)
                        .formFieldWell()
                        .disabled(account.isBusy)
                }
                Button(role: .destructive, action: delete) {
                    Text("Delete account")
                        .type(.strong)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(!canDelete)
                if account.isBusy { ProgressView("Deleting…") }
                if let errorMessage { ProblemText(errorMessage) }
                Button { dismiss() } label: {
                    Text("Keep my account").sheetLink()
                }
                .disabled(account.isBusy)
            }
            .padding(24)
            .padding(.top, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Opaque: this sheet stacks on the account sheet, whose controls must not show (or read) through it.
        .background(HuddlStyle.background)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(560), .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(account.isBusy)
    }

    private static let consequences: [(symbol: String, text: String)] = [
        ("person.slash", "Your name, email, photo and any API keys are removed."),
        ("calendar.badge.minus", "You give up your upcoming RSVPs and leave your groups."),
        ("house", "Groups you own are archived and their upcoming huddlz are cancelled. Members keep the group’s page and past huddlz."),
        ("clock.arrow.circlepath", "Past huddlz show you as “Deleted member.”"),
    ]

    private var canDelete: Bool { !password.isEmpty && !account.isBusy }

    private func delete() {
        guard canDelete else { return }
        isPasswordFocused = false
        errorMessage = nil
        Task {
            errorMessage = await account.deleteAccount(password: password)
            password = ""
            if let errorMessage { AccessibilityNotification.Announcement(errorMessage).post() }
            if account.user == nil { dismiss() }
        }
    }
}
