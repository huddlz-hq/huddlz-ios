import SwiftUI

/// A tab's page: a band of plaza ground under the status bar, and a sheet of paper that slides up over it.
/// Whatever is `pinned` rides the top edge of the sheet and stays when the band is gone.
struct BandPage<Backdrop: View, Band: View, Pinned: View, Content: View>: View {
    @ViewBuilder let backdrop: () -> Backdrop
    @ViewBuilder let band: () -> Band
    @ViewBuilder let pinned: () -> Pinned
    @ViewBuilder let content: () -> Content
    /// Kept apart so that scrolling redraws only the backdrop, not the page.
    @State private var scroll = BandScroll()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { page in
            ScrollView {
                // Not a lazy stack. Its guesses at the height of rows it has not drawn can keep it laying itself out forever, which freezes the app.
                VStack(spacing: 0) {
                    band()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.bandHeight = $0 }
                    pinned()
                        .frame(maxWidth: 672)
                        .frame(maxWidth: .infinity)
                        .background { PinnedGround(scroll: scroll, top: page.safeAreaInsets.top) }
                        // Very large words need the room, so there it scrolls away with the rest.
                        .visualEffect { [pins = !typeSize.isAccessibilitySize] row, place in
                            row.offset(y: pins ? max(0, -place.frame(in: .scrollView).minY) : 0)
                        }
                        .zIndex(1)
                    content()
                        .padding(.horizontal, 16)
                        .frame(maxWidth: 672)
                }
                .padding(.bottom, 24)
                .coordinateSpace(.named(BandPageSpace.content))
                // A short list still fills the sheet.
                .frame(minHeight: page.size.height, alignment: .top)
            }
            // Measured from the top of the page rather than the scroll view's own inset, which grows while it refreshes.
            .onScrollGeometryChange(for: CGFloat.self) { [top = page.safeAreaInsets.top] in $0.contentOffset.y + top } action: { _, y in scroll.y = y }
            .background { BandGround(ground: HuddlStyle.plazaGround(colorScheme), scroll: scroll, top: page.safeAreaInsets.top, backdrop: backdrop).ignoresSafeArea() }
            .overlay(alignment: .top) { StatusShade(scroll: scroll, height: page.safeAreaInsets.top).ignoresSafeArea() }
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .scrollEdgeEffectHidden(true, for: .top)
        .scrollDismissesKeyboard(.immediately)
        // A large title would take the refresh spinner into the bar, and hide it too.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension View {
    /// Pulling down refreshes the page. SwiftUI cancels a refresh when the page redraws during it, so this one runs on its own.
    func refreshes(_ refresh: @escaping @MainActor () async -> Void) -> some View {
        refreshable { await Task { await refresh() }.value }
    }
}

extension BandPage where Backdrop == Color {
    init(@ViewBuilder band: @escaping () -> Band, @ViewBuilder pinned: @escaping () -> Pinned, @ViewBuilder content: @escaping () -> Content) {
        self.init(backdrop: { Color.clear }, band: band, pinned: pinned, content: content)
    }
}

/// For finding where something sits on the page, however far it has scrolled.
nonisolated enum BandPageSpace { case content }

@MainActor
@Observable
final class BandScroll {
    var y: CGFloat = 0 { didSet { let now = bandHeight > 0 && y >= bandHeight - 1; if now != isPinned { isPinned = now } } }
    var bandHeight: CGFloat = 0
    private(set) var isPinned = false
}

let sheetCorner: CGFloat = 28

private struct BandGround<Backdrop: View>: View {
    let ground: Color
    let scroll: BandScroll
    let top: CGFloat
    @ViewBuilder let backdrop: () -> Backdrop

    var body: some View {
        ZStack(alignment: .top) {
            ground
            if !scroll.isPinned {
                backdrop()
                    .frame(height: top + scroll.bandHeight + sheetCorner)
                    // Keeps the clock readable, and softens the edge that shows when the page is pulled down.
                    .overlay(alignment: .top) {
                        LinearGradient(stops: [.init(color: ground, location: 0), .init(color: ground.opacity(0.86), location: 0.7), .init(color: ground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                            .frame(height: top + 20)
                            .allowsHitTesting(false)
                    }
                    .offset(y: scroll.y > 0 ? -scroll.y * 0.5 : -scroll.y)
            }
            UnevenRoundedRectangle(topLeadingRadius: sheetCorner, topTrailingRadius: sheetCorner)
                .fill(HuddlStyle.background)
                .offset(y: max(0, top + scroll.bandHeight - scroll.y))
        }
        .accessibilityHidden(true)
    }
}

/// The top of the sheet, behind whatever is pinned. Give the pinned row at least `sheetCorner` of height to round it.
private struct PinnedGround: View {
    let scroll: BandScroll
    let top: CGFloat

    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: scroll.isPinned ? 0 : sheetCorner, topTrailingRadius: scroll.isPinned ? 0 : sheetCorner)
            .fill(HuddlStyle.background)
            .overlay(alignment: .bottom) { if scroll.isPinned { HuddlStyle.line.frame(height: 1) } }
            .padding(.top, scroll.isPinned ? -top : 0)
    }
}

/// Keeps rows from running under the clock on pages with nothing pinned.
private struct StatusShade: View {
    let scroll: BandScroll
    let height: CGFloat

    var body: some View {
        HuddlStyle.background.frame(height: height).opacity(scroll.isPinned ? 1 : 0).accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// Your picture, which opens your account.
struct AccountButton: View {
    @Environment(AccountStore.self) private var account
    @State private var isShowingAccount = false

    var body: some View {
        Button { isShowingAccount = true } label: {
            Group {
                if let user = account.user {
                    AccountAvatar(user: user, size: 42)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(HuddlStyle.ink)
                        .frame(width: 42, height: 42)
                        .background(.white, in: .circle)
                }
            }
            .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
            .frame(width: 48, height: 48)
            .contentShape(.circle)
        }
        .buttonStyle(CardButtonStyle())
        // One button to assistive tech, without the initials inside it.
        .accessibilityRepresentation { Button("Account") { isShowingAccount = true } }
        .sheet(isPresented: $isShowingAccount) { AccountView() }
    }
}

/// The big words at the top of a tab, with your account beside them.
struct BandHeader: View {
    let title: String
    var subtitle: String?
    /// Takes less room, for when something else matters more.
    var isSmall = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .type(isSmall ? .banner : .hero, keepingWordsWhole: title)
                    .lineSpacing(-4)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .contentTransition(.identity)
                if let subtitle {
                    Text(subtitle).type(.strong).foregroundStyle(HuddlStyle.onGroundSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(HuddlStyle.onGround)
            Spacer(minLength: 0)
            AccountButton()
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        // People crossing the plaza pass behind the words, not through them. Any higher and this would hide the refresh spinner.
        .background { HuddlStyle.plazaGround(colorScheme).opacity(0.86).blur(radius: 8).padding(.horizontal, -40).padding(.bottom, -6).accessibilityHidden(true) }
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    /// Words to show in the empty field, when they are livelier than its name.
    var hint: String?
    /// Told when someone starts and stops typing. Set it to false to put the keyboard away.
    var isFocused: Binding<Bool>?
    /// For a page that is only here to ask this.
    var startsFocused = false
    @FocusState private var hasFocus: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(HuddlStyle.text)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(hint ?? prompt).foregroundStyle(HuddlStyle.metadata))
                .type(.body)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($hasFocus)
                .onChange(of: hasFocus) { _, now in withAnimation(HuddlStyle.spring) { isFocused?.wrappedValue = now } }
                .onChange(of: isFocused?.wrappedValue) { _, wanted in if wanted == false { hasFocus = false } }
                .onAppear { if startsFocused { hasFocus = true } }
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(HuddlStyle.metadata)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            } else if hasFocus {
                Button { hasFocus = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down").foregroundStyle(HuddlStyle.metadata)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide keyboard")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .frame(minHeight: 54)
        .background(HuddlStyle.surface, in: .capsule)
        .overlay { Capsule().strokeBorder(hasFocus ? HuddlStyle.text : HuddlStyle.fieldLine, lineWidth: hasFocus ? 2.5 : 1.3) }
        .contentShape(.capsule)
        .onTapGesture { hasFocus = true }
    }
}

/// A filter. Sunflower when it is narrowing things down.
struct FilterChip: View {
    let title: String
    var symbol: String?
    var opensMenu = false
    let isOn: Bool
    /// Leaves room at the end for another button on the same pill.
    var isJoined = false

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).imageScale(.small).fontWeight(.bold) }
            Text(title).lineLimit(1)
            if opensMenu { Image(systemName: "chevron.down").font(.system(size: 10, weight: .heavy)) }
        }
        .type(.smallStrong)
        .foregroundStyle(isOn ? HuddlStyle.ink : HuddlStyle.text)
        .padding(.leading, 15)
        .padding(.trailing, isJoined ? 6 : 15)
        .frame(minHeight: 40)
        .background(isJoined ? .clear : isOn ? HuddlStyle.picked : HuddlStyle.surface, in: .capsule)
        .overlay { Capsule().strokeBorder(isOn ? .clear : HuddlStyle.lineStrong, lineWidth: 1.2) }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

/// Takes the same words to the other tab.
struct RelatedSearch: View {
    let destination: String
    let text: String
    let perform: (String) -> Void

    var body: some View {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty {
            Button { perform(term) } label: {
                HStack(spacing: 8) {
                    Text("Search \(destination) for “\(term)”").multilineTextAlignment(.leading).lineLimit(2)
                    Image(systemName: "arrow.right").fontWeight(.bold).accessibilityHidden(true)
                }
                .type(.smallStrong)
                .foregroundStyle(HuddlStyle.text)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(CardButtonStyle())
        }
    }
}
