import SwiftUI

struct RegistrationForm: View {
    @Environment(AccountStore.self) private var account
    @Binding var displayName: String
    @Binding var email: String
    let onSuccess: () -> Void
    let onSignIn: () -> Void
    @State private var password = NewPassword()
    @State private var showsPassword = false
    @State private var legalAcceptance = false
    @FocusState private var focusedField: Field?
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Field: Hashable { case name, email, password, visiblePassword }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                FormField("Display name") {
                    TextField("Display name", text: $displayName, prompt: Text("What should people call you?").foregroundStyle(HuddlStyle.metadata))
                        .accessibilityLabel("Display name")
                        .textContentType(.nickname)
                        .textInputAutocapitalization(.words)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .email }
                        .formFieldWell()
                }
                FormField("Email") {
                    TextField("Email", text: $email, prompt: AccountView.emailHint)
                        .accessibilityLabel("Email")
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .focused($focusedField, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focusedField = showsPassword ? .visiblePassword : .password }
                        .formFieldWell()
                }
                FormField("Password") {
                    PasswordField(text: $password.text, isShown: $showsPassword, hint: "At least 8 characters", content: .newPassword, submit: .done,
                                  focus: $focusedField, hidden: .password, shown: .visiblePassword) { focusedField = nil }
                }
                if let feedback = password.feedback {
                    Text(feedback)
                        .type(.tiny)
                        .foregroundStyle(HuddlStyle.metadata)
                }
            }
            Toggle(isOn: $legalAcceptance) {
                Text("I agree to the Terms of Service and Code of Conduct and acknowledge the Privacy Policy.")
                    .type(.tiny)
            }
            .tint(HuddlStyle.accent)
            .accessibilityIdentifier("Accept legal documents")
            let links = Group {
                legalLink("Terms of Service", path: "terms")
                legalLink("Code of Conduct", path: "code-of-conduct")
                legalLink("Privacy Policy", path: "privacy")
            }
            if typeSize.isAccessibilitySize { VStack(spacing: 0) { links } } else { HStack(spacing: 12) { links } }
            if let message = account.message {
                ProblemText(message)
            }
            Button(action: register) {
                HStack {
                    if account.isBusy { ProgressView() }
                    Text(account.isBusy ? "Creating account…" : "Create account")
                }
                .type(.strong)
                .frame(maxWidth: .infinity, minHeight: 36)
            }
            .primaryAction()
            .disabled(!canRegister)
            Button(action: onSignIn) {
                Text("I already have an account").sheetLink()
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .disabled(account.isBusy)
        // Fixing what was wrong takes the complaint away.
        .onChange(of: [displayName, email, password.text]) { account.clearMessage() }
    }

    private func legalLink(_ title: String, path: String) -> some View {
        Link(destination: URL(string: "https://huddlz.com/" + path)!) {
            Text(title)
                .type(.tinyStrong)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
    }

    private var canRegister: Bool {
        !account.isBusy && legalAcceptance && !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && password.isReady
    }

    private func register() {
        guard canRegister else { return }
        focusedField = nil
        Task {
            await account.register(displayName: displayName, email: email, password: password.text,
                                   confirmation: password.text, legalAcceptance: legalAcceptance)
            if account.user != nil {
                password = NewPassword()
                onSuccess()
            }
        }
    }
}
