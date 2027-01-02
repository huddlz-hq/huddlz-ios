import SwiftUI

/// A sheet that opens on the plaza, where the crowd spells something for you above the page.
struct PlazaSheet<Trailing: View, Content: View>: View {
    let title: String
    let subtitle: String
    let word: String
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content
    @State private var plaza = Plaza(people: 380, strollers: 5, seed: 11)
    @State private var spelled: String?
    @State private var headerHeight: CGFloat = 80
    @State private var isVisible = true
    @State private var position = ScrollPosition()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    /// The crowd gives its room to the words when they are very large.
    private var crowdHeight: CGFloat { dynamicTypeSize.isAccessibilitySize ? 12 : 136 }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                band
                content()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .background(HuddlStyle.background, in: .rect(topLeadingRadius: 28, topTrailingRadius: 28))
                    .padding(.top, -28)
            }
        }
        .scrollPosition($position)
        // A sheet that changes what it is for starts again from the top.
        .onChange(of: title) { position.scrollTo(edge: .top) }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // Pulling down shows more ground, and a short page ends in paper.
        .background {
            VStack(spacing: 0) {
                // Shorter than the band, so none of it shows under a short page.
                HuddlStyle.plazaGround(colorScheme).frame(height: 220)
                HuddlStyle.background
            }
            .ignoresSafeArea()
        }
        .presentationBackground(HuddlStyle.background)
        .task(id: word) {
            // Wait for a pause in the typing before sending everyone running.
            if spelled != nil { try? await Task.sleep(for: .milliseconds(450)) }
            if !Task.isCancelled { spelled = word }
        }
    }

    private var band: some View {
        SheetHeader(title: title, subtitle: subtitle, trailing: trailing)
            .foregroundStyle(HuddlStyle.onGround)
            .padding(.horizontal, 20)
            .padding(.top, 26)
            // People crossing the plaza pass behind the words, not through them.
            .background { HuddlStyle.plazaGround(colorScheme).opacity(0.86).blur(radius: 8).padding(.horizontal, -40).padding(.top, -40).padding(.bottom, -2) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            .padding(.bottom, crowdHeight + 28)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background {
                if !dynamicTypeSize.isAccessibilitySize {
                    PlazaView(plaza: plaza, show: .word(spelled ?? word),
                              clear: EdgeInsets(top: headerHeight + 16, leading: 28, bottom: 36, trailing: 28), isPaused: !isVisible)
                        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
                        .accessibilityHidden(true)
                }
            }
            .background(HuddlStyle.plazaGround(colorScheme))
    }
}
