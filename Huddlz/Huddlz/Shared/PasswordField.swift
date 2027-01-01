import SwiftUI

/// A password with an eye to check what was typed.
struct PasswordField<Field: Hashable>: View {
    @Binding var text: String
    @Binding var isShown: Bool
    var hint = ""
    let content: UITextContentType
    let submit: SubmitLabel
    let focus: FocusState<Field?>.Binding
    /// Two fields take turns, so focus has to follow the one on screen.
    let hidden: Field
    let shown: Field
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if isShown {
                    TextField("Password", text: $text, prompt: prompt)
                        .accessibilityLabel("Password")
                        .focused(focus, equals: shown)
                } else {
                    SecureField("Password", text: $text, prompt: prompt)
                        .accessibilityLabel("Password")
                        .focused(focus, equals: hidden)
                }
            }
            .textContentType(content)
            .submitLabel(submit)
            .onSubmit(onSubmit)
            Button {
                isShown.toggle()
                focus.wrappedValue = isShown ? shown : hidden
            } label: {
                Image(systemName: isShown ? "eye.slash" : "eye")
                    .foregroundStyle(HuddlStyle.metadata)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 44, minHeight: 52)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isShown ? "Hide password" : "Show password")
        }
        .formFieldWell(trailingInset: 4)
    }

    private var prompt: Text { Text(verbatim: hint).foregroundStyle(HuddlStyle.metadata) }
}

/// Something went wrong, said where it can’t be missed.
struct ProblemText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true) }
            .type(.smallStrong)
            .foregroundStyle(HuddlStyle.danger)
            .fixedSize(horizontal: false, vertical: true)
    }
}
