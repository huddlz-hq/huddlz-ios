import SwiftUI

enum HuddlStyle {
    /// The huddlz web palette: teal accent, pink for online huddlz, a warm tone for hybrid ones.
    static let accent = Color("AccentColor")
    static let online = Color("OnlineColor")
    static let hybrid = Color("HybridColor")
    static let metadata = Color.primary.opacity(0.68)
    static let background = Color(uiColor: .systemBackground)
    static let surface = Color(uiColor: .secondarySystemBackground)
    static let cardRadius: CGFloat = 16
}

extension View {
    func primaryAction() -> some View {
        modifier(PrimaryAction())
    }
}

private struct PrimaryAction: ViewModifier {
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .foregroundStyle(enabled ? HuddlStyle.background : HuddlStyle.metadata)
    }
}

extension EventType {
    var tint: Color {
        switch self {
        case .inPerson: HuddlStyle.accent
        case .virtual: HuddlStyle.online
        case .hybrid: HuddlStyle.hybrid
        }
    }
}

struct AmbientBackground: View {
    var body: some View {
        HuddlStyle.background.ignoresSafeArea().accessibilityHidden(true)
    }
}

/// Use the same illustration on the row and detail page when there is no cover.
struct CoverArt: View {
    let name: String
    let url: URL?

    var body: some View {
        Color.clear.overlay {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                illustration
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var illustration: some View {
        let (sky, ink, symbol) = palette
        return GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            ZStack {
                sky
                Circle().fill(.white.opacity(0.48))
                    .frame(width: h * 0.52)
                    .position(x: w * 0.72, y: h * 0.28)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.58))
                    path.addCurve(to: CGPoint(x: w, y: h * 0.65),
                                  control1: CGPoint(x: w * 0.4, y: h * 0.94),
                                  control2: CGPoint(x: w * 0.69, y: h * 0.42))
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.addLine(to: CGPoint(x: 0, y: h))
                    path.closeSubpath()
                }
                .fill(ink.opacity(0.19))
                Image(systemName: symbol)
                    .font(.system(size: min(w, h) * 0.44, weight: .medium))
                    .foregroundStyle(ink)
            }
        }
    }

    private var palette: (Color, Color, String) {
        let text = name.lowercased()
        if text.contains("book") {
            return (Color(red: 0.84, green: 0.79, blue: 1), .indigo, "books.vertical.fill")
        }
        if text.contains("coffee") || text.contains("café") {
            return (Color(red: 1, green: 0.83, blue: 0.53), .brown, "cup.and.saucer.fill")
        }
        if text.contains("hik") || text.contains("trail") {
            return (Color(red: 0.65, green: 0.91, blue: 0.82), Color(red: 0.02, green: 0.36, blue: 0.32), "mountain.2.fill")
        }
        if text.contains("elixir") || text.contains("swift") || text.contains("code") || text.contains("otp") {
            return (Color(red: 0.73, green: 0.86, blue: 1), .indigo, "chevron.left.forwardslash.chevron.right")
        }
        return (Color(red: 1, green: 0.76, blue: 0.69), Color(red: 0.66, green: 0.17, blue: 0.26), "sun.horizon.fill")
    }
}

/// A 48-point tile with the month over the day, as on the web app's cards. It is solid rather than glass
/// so it stays readable over busy cover art.
struct DateStamp: View {
    let date: Date
    let timeZone: TimeZone

    var body: some View {
        VStack(spacing: 1) {
            Text(date.formatted(style.month(.abbreviated)).uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(HuddlStyle.accent)
            Text(date.formatted(style.day()))
                .font(.system(size: 18, weight: .bold))
        }
        .frame(width: 48, height: 48)
        .background(HuddlStyle.surface, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary) }
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(style.month(.abbreviated).day()))
    }

    private var style: Date.FormatStyle {
        var style = Date.FormatStyle()
        style.timeZone = timeZone
        return style
    }
}

/// A small capsule with a dot and a label in one tint: event types on cards, RSVP states on the agenda.
struct TintPill: View {
    let title: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().frame(width: 6, height: 6)
            Text(title)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tint.opacity(0.12), in: .capsule)
    }
}

/// A small pill naming the event type in its color.
struct EventTypePill: View {
    let eventType: EventType

    var body: some View {
        TintPill(title: eventType.title, tint: eventType.tint)
    }
}

/// The signed-in member's profile photo, falling back to their initials circle when no photo is set.
struct AccountAvatar: View {
    let user: AccountUser
    var size: CGFloat = 64

    var body: some View {
        let name = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let initials = name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined()
        let fallback = Text(initials.isEmpty ? String(user.email.prefix(1)).uppercased() : initials.uppercased())
            .font(.system(size: size * 0.34, weight: .heavy, design: .rounded))
            .foregroundStyle(HuddlStyle.accent)
            .frame(width: size, height: size)
            .background(HuddlStyle.accent.opacity(0.12), in: .circle)

        Group {
            if let avatarURL = user.avatarURL {
                AsyncImage(url: avatarURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    fallback
                }
                .frame(width: size, height: size)
                .clipShape(.circle)
            } else {
                fallback
            }
        }
        .accessibilityHidden(true)
    }
}

struct GroupTile: View {
    let name: String
    var imageURL: URL? = nil
    var size: CGFloat = 74

    var body: some View {
        CoverArt(name: name, url: imageURL)
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: 16))
    }
}

/// The rounded surface card used for grouped rows on detail pages.
struct SurfaceCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(HuddlStyle.surface)
            .clipShape(.rect(cornerRadius: HuddlStyle.cardRadius))
    }
}

extension View {
    func surfaceCard() -> some View { modifier(SurfaceCard()) }
}

/// A sheet's title and subtitle with a trailing control, as on the canvas's account sheet.
struct SheetHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).foregroundStyle(HuddlStyle.metadata)
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}

/// A form field's label above its content.
struct FormField<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(HuddlStyle.metadata)
                .padding(.leading, 4)
            content()
        }
    }
}

/// The 52-point well a text field sits in: a surface with a hairline ring.
struct FormFieldWell: ViewModifier {
    var trailingInset: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(.leading, 16)
            .padding(.trailing, trailingInset)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(HuddlStyle.surface, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary) }
    }
}

extension View {
    func formFieldWell(trailingInset: CGFloat = 16) -> some View { modifier(FormFieldWell(trailingInset: trailingInset)) }
}

extension Text {
    /// A full-width, 44-point secondary action in a sheet, such as "Forgot password?".
    func sheetLink() -> some View {
        font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
    }
}
