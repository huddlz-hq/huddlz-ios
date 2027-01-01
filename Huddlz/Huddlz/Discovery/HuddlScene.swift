import SwiftUI

/// The crowd doing what a huddl is about, live. Once you are going, you are in it.
struct HuddlScene: View {
    let huddl: Huddl
    var isGoing = false
    var clear = EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
    @State private var plaza: Plaza
    @State private var isVisible = false

    init(huddl: Huddl, isGoing: Bool = false, clear: EdgeInsets = EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)) {
        (self.huddl, self.isGoing, self.clear) = (huddl, isGoing, clear)
        let seed = huddl.id.unicodeScalars.reduce(UInt64(3)) { $0 &* 33 &+ UInt64($1.value) }
        _plaza = State(initialValue: Plaza(people: 54, strollers: 4, seed: seed))
    }

    var body: some View {
        PlazaView(plaza: plaza, show: .scene(huddl.kind, people: min(huddl.kind.usualCrowd, 30)), clear: clear, isPaused: !isVisible, isCloseUp: true)
            .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
            .onAppear { isVisible = true }
            .onChange(of: isGoing, initial: true) { _, going in
                // Everyone else gets there first.
                Task {
                    if going {
                        try? await Task.sleep(for: .seconds(1.2))
                        plaza.bringYouIn()
                    } else {
                        plaza.sendYouAway()
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

extension Huddl {
    /// What the crowd does to act it out.
    var kind: PlazaKind { PlazaKind.about(title, group: hostName ?? "") ?? .chat }
}

/// You RSVP'd: the plaza floods the screen, you run in, and everyone makes room and waves.
struct GoingCelebration: View {
    let huddl: Huddl
    let done: () -> Void
    @State private var plaza = Plaza(people: 70, strollers: 10, seed: 21)
    @State private var isOpen = false
    @State private var hasArrived = false
    @State private var addsToCalendar = false
    @State private var wordsHeight: CGFloat = 300
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        GeometryReader { screen in
            ZStack(alignment: .top) {
                PlazaView(plaza: plaza, show: .scene(huddl.kind, people: min(34, max(20, huddl.kind.usualCrowd))),
                          clear: EdgeInsets(top: screen.safeAreaInsets.top + 16, leading: 10, bottom: wordsHeight + 24, trailing: 10), isCloseUp: true)
                    .ignoresSafeArea()
                VStack {
                    Spacer()
                    words.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
                }
            }
            .background(HuddlStyle.plazaGround(colorScheme).ignoresSafeArea())
            // The plaza spreads from the button that was pressed.
            .mask(alignment: .bottomTrailing) {
                let size = max(screen.size.width, screen.size.height) * 2.6
                Circle()
                    .frame(width: size, height: size)
                    .scaleEffect(isOpen ? 1 : 0.01)
                    .offset(x: size / 2 - 70, y: size / 2 - 40)
                    .ignoresSafeArea()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .presentationBackground(.clear)
        .sensoryFeedback(.success, trigger: hasArrived)
        .sheet(isPresented: $addsToCalendar) { HuddlCalendarEditor(huddl: huddl).ignoresSafeArea() }
        .task {
            if reduceMotion {
                (isOpen, hasArrived) = (true, true)
                plaza.bringYouIn()
            } else {
                // The words and buttons come in with the plaza. Nobody has to wait for the party.
                withAnimation(.easeOut(duration: 0.45)) { isOpen = true }
                try? await Task.sleep(for: .seconds(0.15))
                withAnimation(HuddlStyle.spring) { hasArrived = true }
                plaza.bringYouIn()
                try? await Task.sleep(for: .seconds(1.0))
                plaza.cheer(for: 1.4)
            }
            isTitleFocused = true
        }
        .onDisappear { plaza.sendYouAway() }
    }

    private var words: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("You’re going")
                    .type(.hero)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                    .scaleEffect(hasArrived || reduceMotion ? 1 : 0.6)
                    .opacity(hasArrived ? 1 : 0)
                Text("\(huddl.title)\n\(HuddlDay.plan(for: huddl))")
                    .type(.strong)
                    .foregroundStyle(HuddlStyle.onGroundSoft)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(HuddlStyle.onGround)
            // Holds its place, but nothing to hear or press until it shows.
            if hasArrived { actions.transition(.opacity) } else { actions.hidden() }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { calendar; share.fixedSize() }
                VStack(spacing: 10) { calendar; share }
            }
            Button(action: done) { Text("Done").frame(maxWidth: .infinity) }.primaryAction()
        }
    }

    private var calendar: some View {
        Button { addsToCalendar = true } label: {
            Label("Add to Calendar", systemImage: "calendar.badge.plus").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        }
        .quietAction()
    }

    @ViewBuilder private var share: some View {
        if let url = huddl.webURL {
            ShareLink(item: url, preview: SharePreview(huddl.title, image: Image(.mark))) {
                Label("Share", systemImage: "square.and.arrow.up").lineLimit(1).frame(maxWidth: .infinity)
            }
            .quietAction()
        }
    }
}
