import SwiftUI

struct HuddlAttendanceView: View {
    let id: String
    let title: String
    let lifecycleState: String
    let endsAt: Date
    let status: HuddlAttendanceStore
    /// Called when an RSVP goes through.
    let celebrate: () -> Void
    @Environment(AccountStore.self) private var account
    @Environment(\.scenePhase) private var scenePhase
    @State private var retry = UUID()
    @State private var showsAccount = false
    @State private var confirmsCancel = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let user = account.user {
                if status.loadedUserID == user.id, let attendance = status.attendance {
                    // The RSVP row: state on the left, the one action on the right; it stacks at large text sizes.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            state(attendance)
                            Spacer(minLength: 8)
                            action(for: attendance)
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            state(attendance)
                            action(for: attendance)
                        }
                    }
                    .barPanel()
                } else if status.loadedUserID == user.id, status.loadFailed {
                    HStack(spacing: 12) {
                        Text("Couldn’t check your RSVP.").foregroundStyle(HuddlStyle.metadata)
                        Spacer(minLength: 8)
                        Button("Try checking RSVP again") { retry = UUID() }.quietAction()
                    }
                    .barPanel()
                } else {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Checking your RSVP…").foregroundStyle(HuddlStyle.metadata)
                    }
                    .barPanel()
                }
            } else if !acceptsChanges {
                Text("RSVPs are closed for this huddl.").type(.smallStrong).foregroundStyle(HuddlStyle.soft).barPanel()
            } else {
                Button {
                    status.askForSpot()
                    showsAccount = true
                } label: {
                    Text("Sign in to RSVP").frame(maxWidth: .infinity)
                }
                .primaryAction()
            }
            if let actionError = status.actionError, !status.offersWaitlist || !actionError.localizedCaseInsensitiveContains("huddl is full") {
                ProblemText(actionError).barPanel()
            }
        }
        .sheet(isPresented: $showsAccount, onDismiss: {
            // They already said they were in. Signing in was the only thing in the way.
            Task { if await status.takeSpotAskedFor(huddlID: id, account: account) { celebrate() } }
        }, content: { AccountView(going: title) })
        .task(id: RequestID(userID: account.user?.id, phase: scenePhase, retry: retry)) {
            if scenePhase == .active {
                await status.load(huddlID: id, account: account)
            } else {
                status.clear()
            }
        }
    }

    private func state(_ attendance: AttendanceState) -> some View {
        HStack(spacing: 12) {
            Image(systemName: attendance.symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(attendance == .waitlisted ? HuddlStyle.hybrid : attendance == .confirmed ? HuddlStyle.success : HuddlStyle.metadata)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.offersWaitlist ? "This huddl is full" : attendance.title).type(.strong)
                if status.isChanging {
                    ProgressView("Updating RSVP…").type(.tiny).controlSize(.small)
                } else if !acceptsChanges {
                    Text("RSVPs are closed for this huddl.").type(.tiny).foregroundStyle(HuddlStyle.metadata)
                } else if attendance == .waitlisted {
                    Text("If a spot opens, it’s yours and we’ll email you.").type(.tiny).foregroundStyle(HuddlStyle.metadata).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private func action(for attendance: AttendanceState) -> some View {
        if acceptsChanges {
            if attendance == .none {
                Button { change(status.offersWaitlist ? .waitlist : .reserve) } label: {
                    Text(status.offersWaitlist ? "Join waitlist" : "RSVP").padding(.horizontal, status.offersWaitlist ? 0 : 14)
                }
                .primaryAction()
                .disabled(status.isChanging)
            } else {
                Button(attendance == .waitlisted ? "Leave waitlist" : "Cancel RSVP") { confirmsCancel = true }
                    .buttonStyle(.plain)
                    .type(.smallStrong)
                    .foregroundStyle(HuddlStyle.soft)
                    .underline()
                    .frame(minHeight: 44)
                    .disabled(status.isChanging)
                    // Someone else may take it, so a slip of the thumb shouldn’t cost a spot.
                    .confirmationDialog(attendance == .waitlisted ? "Leave the waitlist?" : "Give up your spot?", isPresented: $confirmsCancel, titleVisibility: .visible) {
                        Button(attendance == .waitlisted ? "Give up my place in line" : "Give up my spot", role: .destructive) { change(.cancel) }
                        Button(attendance == .waitlisted ? "Stay on the waitlist" : "Keep my spot", role: .cancel) {}
                    }
            }
        }
    }

    private func change(_ action: RSVPAction) {
        guard acceptsChanges else { return }
        Task {
            await status.change(huddlID: id, action: action, account: account)
            if action == .reserve, status.attendance == .confirmed { celebrate() }
        }
    }

    private var acceptsChanges: Bool { RSVPWindow.isOpen(lifecycleState: lifecycleState, endsAt: endsAt) }

    private struct RequestID: Equatable {
        let userID: String?
        let phase: ScenePhase
        let retry: UUID
    }

}

private extension View {
    func barPanel() -> some View {
        padding(.leading, 18)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .background(HuddlStyle.surface, in: .rect(cornerRadius: 30))
            .overlay { RoundedRectangle(cornerRadius: 30).strokeBorder(HuddlStyle.lineStrong) }
            .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
    }
}
