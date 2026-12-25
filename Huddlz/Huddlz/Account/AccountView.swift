import SwiftUI

struct AccountView: View {
    @Environment(AccountStore.self) private var account
    @Environment(PushNotificationStore.self) private var notifications
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var email = ""
    @State private var password = ""
    @State private var showsPassword = false
    @State private var isResettingPassword = false
    @State private var isRegistering = false
    @State private var isChoosingHome = false
    @State private var isDeletingAccount = false
    @State private var showsBlockedPeople = false
    @State private var showsNotifications = false
    @State private var editName = false
    @State private var editCity = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case email, password, visiblePassword }

    var body: some View {
        Group {
            if isChoosingHome, account.user != nil {
                SignupLocationView { dismiss() }
            } else {
                accountContent
            }
        }
        .closesForNotification()
    }

    private var accountContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: account.user == nil ? 22 : 16) {
                SheetHeader(title: title, subtitle: subtitle) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Close account")
                    .disabled(account.isBusy)
                }
                if let user = account.user {
                    identity(user)
                    VStack(spacing: 0) {
                        accountRow("Home city", symbol: "mappin.and.ellipse", value: account.homeCity?.name) {
                            editCity = true
                        }
                        Divider().padding(.horizontal, 16)
                        accountRow("Notifications", symbol: "bell", value: notificationsValue) { showsNotifications = true }
                        Divider().padding(.horizontal, 16)
                        accountRow("Blocked people", symbol: "hand.raised") { showsBlockedPeople = true }
                    }
                    .surfaceCard()
                    .disabled(account.isBusy)
                    Button { Task { await account.signOut(phoneID: notifications.phoneID(of: user.id)) } } label: {
                        Text("Sign out")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                    .disabled(account.isBusy)
                } else if isRegistering {
                    RegistrationForm(email: $email, onSuccess: { isChoosingHome = true }, onSignIn: {
                        account.clearMessage()
                        isRegistering = false
                    })
                } else {
                    signInForm
                }
                if account.isBusy && !isRegistering { ProgressView("Please wait…") }
                if account.canRetrySession {
                    Button("Try checking account again") { Task { await account.restore() } }
                        .buttonStyle(.bordered)
                        .disabled(account.isBusy)
                }
                if !isRegistering, let message = account.message {
                    Text(message).foregroundStyle(.secondary)
                }
                if !isRegistering {
                    supportAndLegalLinks
                }
                if account.user != nil {
                    Button(role: .destructive) { isDeletingAccount = true } label: {
                        Text("Delete account").sheetLink()
                    }
                    .disabled(account.isBusy)
                }
            }
            .padding(24)
            .padding(.top, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            // The reset sheet stacks on this one; its fields must not be read (or tapped) through it.
            .accessibilityHidden(isResettingPassword || isDeletingAccount || showsBlockedPeople || showsNotifications || editCity || editName)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(HuddlStyle.background)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize || isRegistering ? [.large] : [.height(account.user == nil ? 760 : 740), .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(account.isBusy)
        .sheet(isPresented: $isResettingPassword) { PasswordResetView(email: $email) }
        .sheet(isPresented: $isDeletingAccount) { DeleteAccountView() }
        .sheet(isPresented: $showsBlockedPeople) { BlockedPeopleView() }
        .sheet(isPresented: $showsNotifications) { NotificationSettingsView() }
        .sheet(isPresented: $editName) {
            DisplayNameView(name: account.user?.displayName ?? "")
        }
        .sheet(isPresented: $editCity) {
            SignupLocationView(editing: true) { editCity = false }
        }
        .onChange(of: account.user?.id) {
            editName = false
            editCity = false
        }
        .task(id: account.user?.id) {
            if account.user != nil, account.homeCity == nil { _ = try? await account.searchDefaults() }
        }
    }

    private var notificationsValue: String {
        switch notifications.status {
        case .on, .turningOn: "On"
        case .off, .blocked, .failed: "Off"
        }
    }

    private var title: String {
        account.user != nil ? "Your account" : (isRegistering ? "Create your account" : "Welcome back")
    }

    private var subtitle: String {
        account.user != nil ? "You’re signed in." : (isRegistering ? "Find your people. Join a huddl." : "Sign in to huddlz")
    }

    private var signInForm: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                FormField("Email") {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .focused($focusedField, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focusedField = showsPassword ? .visiblePassword : .password }
                        .formFieldWell()
                }
                FormField("Password") {
                    HStack(spacing: 0) {
                        Group {
                            if showsPassword {
                                TextField("Password", text: $password)
                                    .focused($focusedField, equals: .visiblePassword)
                            } else {
                                SecureField("Password", text: $password)
                                    .focused($focusedField, equals: .password)
                            }
                        }
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit { signIn() }
                        Button {
                            showsPassword.toggle()
                            focusedField = showsPassword ? .visiblePassword : .password
                        } label: {
                            Image(systemName: showsPassword ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 52)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showsPassword ? "Hide password" : "Show password")
                    }
                    .formFieldWell(trailingInset: 4)
                }
            }
            Button(action: signIn) {
                Text("Sign in")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .primaryAction()
            .disabled(!canSignIn)
            VStack(spacing: 0) {
                Button {
                    focusedField = nil
                    password = ""
                    showsPassword = false
                    isResettingPassword = true
                } label: {
                    Text("Forgot password?").sheetLink()
                }
                Button {
                    focusedField = nil
                    password = ""
                    showsPassword = false
                    account.clearMessage()
                    isRegistering = true
                } label: {
                    Text("Create an account").sheetLink()
                }
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .disabled(account.isBusy)
    }

    private var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty && !account.isBusy
    }

    private func identity(_ user: AccountUser) -> some View {
        let name = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return HStack(spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize { AccountAvatar(user: user, size: 54) }
            VStack(alignment: .leading, spacing: 4) {
                if !name.isEmpty { Text(name).font(.title3.bold()) }
                Text(user.email).font(.subheadline).foregroundStyle(.secondary)
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { editName = true } label: {
                Label("Edit display name", systemImage: "pencil")
                    .labelStyle(.iconOnly)
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .disabled(account.isBusy)
        }
        .padding(16)
        .surfaceCard()
    }

    private func accountRow(_ title: String, symbol: String, value: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.subheadline.weight(.medium))
                    .layoutPriority(1)
                Spacer(minLength: 8)
                if let value { Text(value).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.trailing) }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var supportAndLegalLinks: some View {
        VStack(spacing: 0) {
            externalLinkRow("Help & Support", path: "help")
            Divider().padding(.horizontal, 16)
            externalLinkRow("Privacy Policy", path: "privacy")
            Divider().padding(.horizontal, 16)
            externalLinkRow("Terms of Service", path: "terms")
            Divider().padding(.horizontal, 16)
            externalLinkRow("Code of Conduct", path: "code-of-conduct")
        }
        .surfaceCard()
    }

    private func externalLinkRow(_ title: String, path: String) -> some View {
        Link(destination: URL(string: "https://huddlz.com/" + path)!) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
    }

    private func signIn() {
        guard canSignIn else { return }
        focusedField = nil
        Task {
            await account.signIn(email: email, password: password)
            password = ""
            showsPassword = false
            if account.user != nil { dismiss() }
        }
    }
}
