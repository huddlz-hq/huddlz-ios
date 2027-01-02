import SwiftUI

struct AccountView: View {
    /// What signing in is for, such as "Coffee with neighbors".
    var going: String?
    @AppStorage("hasSignedIn") private var hasSignedIn = false
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var iconWidth: CGFloat = 20
    @State private var email = ""
    @State private var newName = ""
    @State private var password = ""
    @State private var showsPassword = false
    @State private var isResettingPassword = false
    @State private var isRegistering = false
    @State private var isChoosingHome = false
    @State private var isDeletingAccount = false
    @State private var showsBlockedPeople = false
    @State private var editName = false
    @State private var editCity = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case email, password, visiblePassword }

    var body: some View {
        if isChoosingHome, account.user != nil {
            SignupLocationView(going: going) { dismiss() }
        } else {
            accountContent
        }
    }

    private var accountContent: some View {
        PlazaSheet(title: title, subtitle: subtitle, word: word) {
            CloseButton(label: "Close account", background: HuddlStyle.surface) { dismiss() }
                .disabled(account.isBusy)
        } content: {
            VStack(alignment: .leading, spacing: account.user == nil ? 22 : 16) {
                if let user = account.user {
                    identity(user)
                    VStack(spacing: 0) {
                        accountRow("Home city", symbol: "mappin.and.ellipse", value: account.homeCity?.name) {
                            editCity = true
                        }
                        Divider().padding(.horizontal, 16)
                        accountRow("Blocked people", symbol: "hand.raised") { showsBlockedPeople = true }
                    }
                    .surfaceCard()
                    .disabled(account.isBusy)
                    Button { Task { await account.signOut() } } label: {
                        Text("Sign out")
                            .type(.strong)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .quietAction()
                    .disabled(account.isBusy)
                } else if isRegistering {
                    RegistrationForm(displayName: $newName, email: $email, onSuccess: { isChoosingHome = true }, onSignIn: {
                        account.clearMessage()
                        isRegistering = false
                    })
                } else if account.hasJustLeft {
                    Button { dismiss() } label: { Text("Keep browsing").frame(maxWidth: .infinity) }.primaryAction()
                } else {
                    signInForm
                }
                if account.isBusy && !isRegistering { ProgressView("Please wait…") }
                if account.canRetrySession {
                    Button("Try checking account again") { Task { await account.restore() } }
                        .quietAction()
                        .disabled(account.isBusy)
                }
                if !isRegistering, let message = account.message { ProblemText(message) }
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // The reset sheet stacks on this one; its fields must not be read (or tapped) through it.
        .accessibilityHidden(isResettingPassword || isDeletingAccount || showsBlockedPeople || editCity || editName)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(account.isBusy)
        .sheet(isPresented: $isResettingPassword) { PasswordResetView(email: $email) }
        .sheet(isPresented: $isDeletingAccount) { DeleteAccountView() }
        .sheet(isPresented: $showsBlockedPeople) { BlockedPeopleView() }
        .sheet(isPresented: $editName) {
            DisplayNameView(name: account.user?.displayName ?? "")
        }
        .sheet(isPresented: $editCity) {
            SignupLocationView(editing: true) { editCity = false }
        }
        // A goodbye is said once.
        .onDisappear { account.clearMessage() }
        // Someone new here with somewhere to be needs an account, not a sign-in form.
        .onAppear { if going != nil, !hasSignedIn, account.user == nil { isRegistering = true } }
        .onChange(of: account.user?.id) {
            if account.user != nil { hasSignedIn = true }
            editName = false
            editCity = false
        }
        .task(id: account.user?.id) {
            if account.user != nil, account.homeCity == nil { _ = try? await account.searchDefaults() }
        }
    }

    private var title: String {
        if account.hasJustLeft { return "Your account was deleted." }
        return account.user != nil ? "Your account" : (isRegistering ? "Create your account" : "Welcome back")
    }

    /// What the crowd spells: your first name, even as you type it.
    private var word: String {
        if account.hasJustLeft { return "bye" }
        let name = account.user?.displayName ?? (isRegistering ? newName : "")
        return name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "hi"
    }

    private var subtitle: String {
        if account.hasJustLeft { return "Thanks for coming." }
        return account.user != nil ? "You’re signed in." : going.map { isRegistering ? "Join huddlz to go to \($0)." : "Sign in to go to \($0)." }
            ?? (isRegistering ? "Find your people. Join a huddl." : "Sign in to huddlz")
    }

    private var signInForm: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                FormField("Email") {
                    TextField("Email", text: $email, prompt: Self.emailHint)
                        .accessibilityLabel("Email")
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .focused($focusedField, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focusedField = showsPassword ? .visiblePassword : .password }
                        .formFieldWell()
                }
                FormField("Password") {
                    PasswordField(text: $password, isShown: $showsPassword, content: .password, submit: .go,
                                  focus: $focusedField, hidden: .password, shown: .visiblePassword, onSubmit: signIn)
                }
            }
            Button(action: signIn) {
                Text("Sign in")
                    .type(.strong)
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

    static let emailHint = Text(verbatim: "you@example.com").foregroundStyle(HuddlStyle.metadata)

    private var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty && !account.isBusy
    }

    private func identity(_ user: AccountUser) -> some View {
        let name = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return HStack(spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize { AccountAvatar(user: user, size: 54) }
            VStack(alignment: .leading, spacing: 4) {
                if !name.isEmpty { Text(name).type(.section) }
                Text(user.email).type(.small).foregroundStyle(HuddlStyle.metadata)
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { editName = true } label: {
                Label("Edit display name", systemImage: "pencil")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(HuddlStyle.text)
                    .frame(width: 44, height: 44)
                    .overlay { Circle().strokeBorder(HuddlStyle.lineStrong, lineWidth: 1.5) }
                    .contentShape(.circle)
            }
            .buttonStyle(CardButtonStyle())
            .disabled(account.isBusy)
        }
        .padding(16)
        .surfaceCard()
    }

    private func accountRow(_ title: String, symbol: String, value: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Label(title, systemImage: symbol).type(.smallStrong).labelReservedIconWidth(iconWidth)
                        Spacer(minLength: 8)
                        if let value { Text(value).type(.small).foregroundStyle(HuddlStyle.metadata) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Label(title, systemImage: symbol).type(.smallStrong).labelReservedIconWidth(iconWidth)
                        if let value { Text(value).type(.small).foregroundStyle(HuddlStyle.metadata) }
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .type(.tinyStrong)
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
                    .type(.smallStrong)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.forward")
                    .type(.tinyStrong)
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
