import SwiftUI

struct PageHeader: View {
    let title: String
    let openAccount: () -> Void
    @Environment(AccountStore.self) private var account

    var body: some View {
        HStack {
            Text(title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button(action: openAccount) {
                Group {
                    if let user = account.user {
                        AccountAvatar(user: user, size: 38)
                    } else {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 34))
                            .foregroundStyle(HuddlStyle.accent)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Account")
        }
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(HuddlStyle.metadata))
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.search)
                .onSubmit { focused = false }
            if !text.isEmpty {
                Button { text = ""; focused = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .frame(minHeight: 46)
        .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 15))
    }
}

struct BrowseHeader<Controls: View>: View {
    let title: String
    let prompt: String
    @Binding var text: String
    let openAccount: () -> Void
    @ViewBuilder let controls: () -> Controls

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: title, openAccount: openAccount)
            SearchField(prompt: prompt, text: $text)
            controls()
        }
        .padding(.bottom, 4)
    }
}

struct RelatedSearch: View {
    let destination: String
    let text: String
    let perform: (String) -> Void

    var body: some View {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty {
            Button { perform(term) } label: {
                HStack {
                    Text("Search \(destination) for “\(term)”").multilineTextAlignment(.leading).lineLimit(2)
                    Image(systemName: "arrow.right").accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
        }
    }
}
