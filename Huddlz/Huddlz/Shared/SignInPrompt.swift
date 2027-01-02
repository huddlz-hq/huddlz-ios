import SwiftUI

/// Wraps a signed-in tab. Signed-out visitors see what it holds and can sign in without leaving it,
/// once the saved session has been checked.
struct SignedInContent<Content: View>: View {
    let title: String
    let kind: PlazaKind
    let description: String
    /// Leave the picture out where there is one already.
    var showsScene = true
    @ViewBuilder let content: () -> Content
    @Environment(AccountStore.self) private var account
    @State private var showsAccount = false

    var body: some View {
        Group {
            if account.user != nil {
                content()
            } else if account.isBusy {
                ProgressView("Checking your account…")
                    .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                PlazaMessage(title: title, message: description, kind: kind, showsScene: showsScene) {
                    Button { showsAccount = true } label: { Text("Sign in").frame(minWidth: 200) }.primaryAction()
                }
            }
        }
        .sheet(isPresented: $showsAccount) { AccountView() }
    }
}
