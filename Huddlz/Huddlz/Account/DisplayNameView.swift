import SwiftUI

struct DisplayNameView: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focused: Bool
    @State var name: String
    @State private var errorMessage: String?

    private var canSave: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != account.user?.displayName && !account.isBusy
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(title: "Edit display name", subtitle: "This is how others see you on huddlz.") { EmptyView() }
                FormField("Display name") {
                    TextField("Display name", text: $name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { save() }
                        .formFieldWell()
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.secondary) }
                Button(action: save) {
                    Text(account.isBusy ? "Saving…" : "Save name")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .primaryAction()
                .disabled(!canSave)
                Button { dismiss() } label: { Text("Cancel").sheetLink() }
            }
            .disabled(account.isBusy)
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(account.isBusy)
        .onAppear { focused = true }
    }

    private func save() {
        guard canSave else { return }
        focused = false
        errorMessage = nil
        Task {
            do {
                try await account.saveDisplayName(name)
                dismiss()
            } catch {
                let message = "Couldn’t save your name. Check your connection and try a name without links or contact details."
                errorMessage = message
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}
