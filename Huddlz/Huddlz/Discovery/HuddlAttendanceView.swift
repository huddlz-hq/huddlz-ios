import SwiftUI

struct HuddlAttendanceView: View {
    let id: String
    let lifecycleState: String
    let endsAt: Date
    @Environment(AccountStore.self) private var account
    @Environment(\.scenePhase) private var scenePhase
    @State private var status = HuddlAttendanceStore()
    @State private var retry = UUID()
    @State private var showsAccount = false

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
                        Text("Couldn’t check your RSVP.").foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Button("Try checking RSVP again") { retry = UUID() }.buttonStyle(.bordered)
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
                Text("RSVPs are closed for this huddl.").foregroundStyle(.secondary).barPanel()
            } else {
                Button { showsAccount = true } label: {
                    Text("Sign in to RSVP").frame(maxWidth: .infinity, minHeight: 32)
                }
                .primaryAction()
            }
            if let actionError = status.actionError, !status.offersWaitlist || actionError != "This huddl is full" {
                Text(actionError).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $showsAccount) { AccountView() }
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
                .font(.title2)
                .foregroundStyle(attendance == .waitlisted ? HuddlStyle.hybrid : HuddlStyle.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.offersWaitlist ? "This huddl is full" : attendance.title).font(.headline)
                if status.isChanging {
                    ProgressView("Updating RSVP…").font(.footnote).controlSize(.small)
                } else if !acceptsChanges {
                    Text("RSVPs are closed for this huddl.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func action(for attendance: AttendanceState) -> some View {
        if acceptsChanges {
            if attendance == .none {
                Button(status.offersWaitlist ? "Join waitlist" : "RSVP") {
                    change(status.offersWaitlist ? .waitlist : .reserve)
                }
                .primaryAction()
                .controlSize(.large)
                .disabled(status.isChanging)
            } else {
                Button(attendance == .waitlisted ? "Leave waitlist" : "Cancel RSVP") { change(.cancel) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HuddlStyle.metadata)
                    .frame(minHeight: 44)
                    .disabled(status.isChanging)
            }
        }
    }

    private func change(_ action: RSVPAction) {
        guard acceptsChanges else { return }
        Task { await status.change(huddlID: id, action: action, account: account) }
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
        padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(.regularMaterial, in: .rect(cornerRadius: HuddlStyle.cardRadius))
            .overlay { RoundedRectangle(cornerRadius: HuddlStyle.cardRadius).strokeBorder(.quaternary) }
    }
}
