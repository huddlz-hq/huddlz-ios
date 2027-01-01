import SwiftUI

/// The huddlz colors: warm paper and sunflower by day, indigo and lamplight by night.
/// They match the website's tokens of the same names.
enum HuddlStyle {
    static let background = day(0xF6F4EE, night: 0x120E24)
    static let surface = day(0xFFFFFF, night: 0x1B1636)
    static let inset = day(0xEFECE3, night: 0x261F49)
    static let line = day(0xE4E0D3, night: 0x2F2854)
    static let lineStrong = day(0xCBC5B2, night: 0x463D75)
    static let fieldLine = day(0x8B836B, night: 0x6F65A0)

    static let text = day(0x1B1503, night: 0xF8F6FF)
    static let soft = day(0x4B4430, night: 0xCBC5E6)
    static let metadata = day(0x69614A, night: 0xA39BC6)

    /// What you can press: ink by day, sunflower by night.
    static let accent = Color("AccentColor")
    static let onAccent = day(0xFFD21F, night: 0x1B1503)
    static let accentSoft = day(0xFFF0B0, night: 0x3A3040)
    /// What is chosen.
    static let picked = Color(hex: 0xFFD21F)
    static let ink = Color(hex: 0x1B1503)
    /// Your turquoise coat on the plaza.
    static let you = Color(hex: 0x18CBD4)

    /// The ground of the plaza, which runs under the top of every tab.
    static let ground = Color("LaunchGround")
    /// The ground around a live plaza, which turns to sunset before the lamps come on.
    static func plazaGround(_ scheme: ColorScheme) -> Color {
        PlazaHour(date: .now, isDark: scheme == .dark) == .evening ? Color(hex: 0xFF8F5E) : ground
    }
    static let onGround = day(0x1B1503, night: 0xFFFFFF)
    static let onGroundSoft = day(0x4A3D0C, night: 0xCFC8F3)

    static let online = day(0x5A2DB5, night: 0xC9B1FF)
    static let onlineSoft = day(0xECE4FB, night: 0x33265F)
    static let hybrid = day(0x8F4300, night: 0xFFB27D)
    static let hybridSoft = day(0xFFE7D1, night: 0x47291F)
    static let success = day(0x0F7A52, night: 0x5FDCA0)
    static let successSoft = day(0xD9F2E4, night: 0x173B3B)
    /// The road past the houses.
    static let street = day(0x1B1503, night: 0x0D091D)
    static let danger = day(0xB3261E, night: 0xFF9D8F)
    static let live = Color(hex: 0xD63A25)

    static let cardRadius: CGFloat = 18
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.62)

    /// SwiftUI may resolve a color on any thread, so nothing here can belong to the main actor.
    nonisolated private static func day(_ light: UInt32, night dark: UInt32) -> Color {
        Color(uiColor: UIColor { @Sendable in $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

// MARK: Type

/// One step of the type scale. Everything is Archivo: wide and heavy to announce, regular to read.
struct HuddlType: Sendable {
    let size: CGFloat
    let weight: CGFloat
    let width: CGFloat
    var tracking: CGFloat = 0
    let scalesLike: Font.TextStyle

    static let hero = HuddlType(size: 36, weight: 900, width: 118, tracking: -0.035, scalesLike: .largeTitle)
    static let title = HuddlType(size: 29, weight: 850, width: 116, tracking: -0.03, scalesLike: .largeTitle)
    static let banner = HuddlType(size: 24, weight: 850, width: 112, tracking: -0.03, scalesLike: .title3)
    static let section = HuddlType(size: 21, weight: 800, width: 116, tracking: -0.025, scalesLike: .title3)
    static let card = HuddlType(size: 18, weight: 800, width: 110, tracking: -0.02, scalesLike: .headline)
    static let strong = HuddlType(size: 16, weight: 700, width: 104, scalesLike: .headline)
    static let body = HuddlType(size: 16.5, weight: 450, width: 100, scalesLike: .body)
    static let small = HuddlType(size: 15, weight: 480, width: 100, scalesLike: .subheadline)
    static let smallStrong = HuddlType(size: 15, weight: 680, width: 103, scalesLike: .subheadline)
    static let tiny = HuddlType(size: 13, weight: 560, width: 101, scalesLike: .footnote)
    static let tinyStrong = HuddlType(size: 13, weight: 720, width: 104, scalesLike: .footnote)

    @MainActor private static var fonts: [Key: Font] = [:]
    private struct Key: Hashable { let size, weight, width: CGFloat }

    func points(at typeSize: DynamicTypeSize) -> CGFloat {
        let style = switch scalesLike {
        case .largeTitle: UIFont.TextStyle.largeTitle
        case .title3: UIFont.TextStyle.title3
        case .headline: UIFont.TextStyle.headline
        case .subheadline: UIFont.TextStyle.subheadline
        case .footnote: UIFont.TextStyle.footnote
        default: UIFont.TextStyle.body
        }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        return UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits)
    }

    @MainActor func font(at typeSize: DynamicTypeSize, bold: Bool = false) -> Font {
        let key = Key(size: points(at: typeSize), weight: min(900, weight + (bold ? 150 : 0)), width: width)
        if let ready = Self.fonts[key] { return ready }
        let font = Font(Archivo.font(size: key.size, weight: key.weight, width: key.width))
        Self.fonts[key] = font
        return font
    }
}

private struct TypedWhole: ViewModifier {
    let type: HuddlType
    let text: String
    @State private var room: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .type(fitted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
    }

    private var fitted: HuddlType {
        guard typeSize > .large, room > 0 else { return type }
        let points = type.points(at: typeSize)
        let font = Archivo.font(size: points, weight: type.weight, width: type.width)
        let widest = text.split(separator: " ").map { NSAttributedString(string: String($0), attributes: [.font: font]).size().width }.max() ?? 0
        guard widest > room else { return type }
        return HuddlType(size: type.size * room / widest, weight: type.weight, width: type.width, tracking: type.tracking, scalesLike: type.scalesLike)
    }
}

private struct Typed: ViewModifier {
    let type: HuddlType
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.legibilityWeight) private var legibility

    func body(content: Content) -> some View {
        content
            .font(type.font(at: typeSize, bold: legibility == .bold))
            .tracking(type.tracking * type.points(at: typeSize))
    }
}

extension View {
    /// Sets type that grows with the person's text size and honors Bold Text.
    func type(_ type: HuddlType) -> some View { modifier(Typed(type: type)) }

    /// The same, but stops growing before the longest word would break across lines.
    func type(_ type: HuddlType, keepingWordsWhole text: String) -> some View { modifier(TypedWhole(type: type, text: text)) }
}

// MARK: Buttons

/// A pill that squashes a little when you press it.
struct HuddlButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet, sunny, danger }

    let kind: Kind
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.strong)
            .foregroundStyle(ink)
            .padding(.horizontal, 20)
            .frame(minHeight: 50)
            .background(fill, in: .capsule)
            .overlay { if kind == .quiet { Capsule().strokeBorder(HuddlStyle.lineStrong, lineWidth: 1.5) } }
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
    }

    private var ink: Color {
        guard enabled else { return HuddlStyle.metadata }
        return switch kind {
        case .primary: HuddlStyle.onAccent
        case .quiet: HuddlStyle.text
        case .sunny: HuddlStyle.ink
        case .danger: .white
        }
    }

    private var fill: Color {
        guard enabled else { return HuddlStyle.inset }
        return switch kind {
        case .primary: HuddlStyle.accent
        case .quiet: HuddlStyle.surface
        case .sunny: HuddlStyle.picked
        case .danger: HuddlStyle.live
        }
    }
}

/// Cards sink slightly under a finger, so it is plain that they open.
struct CardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

extension View {
    func primaryAction() -> some View { buttonStyle(HuddlButtonStyle(kind: .primary)) }
    func quietAction() -> some View { buttonStyle(HuddlButtonStyle(kind: .quiet)) }
}

/// The round button that closes a sheet.
struct CloseButton: View {
    let label: String
    var background = HuddlStyle.inset
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(HuddlStyle.text)
                .frame(width: 36, height: 36)
                .background(background, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityLabel(label)
    }
}

// MARK: Surfaces

struct AmbientBackground: View {
    var body: some View { HuddlStyle.background.ignoresSafeArea().accessibilityHidden(true) }
}

/// The white card, lilac by night, that rows and facts sit on.
struct SurfaceCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(HuddlStyle.surface)
            .clipShape(.rect(cornerRadius: HuddlStyle.cardRadius))
            .overlay { RoundedRectangle(cornerRadius: HuddlStyle.cardRadius).strokeBorder(HuddlStyle.line) }
    }
}

extension View {
    func surfaceCard() -> some View { modifier(SurfaceCard()) }
}

/// A small label with its own color: what kind of huddl it is, or where you stand with it.
struct TintPill: View {
    let title: String
    var symbol: String?
    var tint = HuddlStyle.text
    var fill = HuddlStyle.inset

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) }
            Text(title)
        }
        .type(.tinyStrong)
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(fill, in: .capsule)
        .fixedSize()
    }
}

extension EventType {
    var tint: Color {
        switch self {
        case .inPerson: HuddlStyle.text
        case .virtual: HuddlStyle.online
        case .hybrid: HuddlStyle.hybrid
        }
    }

    var fill: Color {
        switch self {
        case .inPerson: HuddlStyle.inset
        case .virtual: HuddlStyle.onlineSoft
        case .hybrid: HuddlStyle.hybridSoft
        }
    }
}

struct EventTypePill: View {
    let eventType: EventType

    var body: some View { TintPill(title: eventType.title, tint: eventType.tint, fill: eventType.fill) }
}

struct AttendancePill: View {
    let attendance: AttendanceState

    var body: some View {
        switch attendance {
        case .confirmed: TintPill(title: "Going", symbol: "checkmark", tint: HuddlStyle.success, fill: HuddlStyle.successSoft)
        case .waitlisted: TintPill(title: "Waitlisted", symbol: "clock", tint: HuddlStyle.hybrid, fill: HuddlStyle.hybridSoft)
        case .none: EmptyView()
        }
    }
}

/// It has started: a red label with a beating dot.
struct LivePill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Circle().frame(width: 7, height: 7)
                .phaseAnimator([1.0, 0.25]) { dot, phase in dot.opacity(reduceMotion ? 1 : phase) } animation: { _ in .easeInOut(duration: 0.8) }
            Text("Live now")
        }
        .type(.tinyStrong)
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(HuddlStyle.live, in: .capsule)
        .fixedSize()
    }
}

// MARK: Forms

/// A sheet's title and subtitle with a trailing control.
struct SheetHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).type(.title).accessibilityAddTraits(.isHeader)
                Text(subtitle).type(.body).opacity(0.78)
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
            Text(title).type(.tinyStrong).foregroundStyle(HuddlStyle.soft).padding(.leading, 4).accessibilityHidden(true)
            content()
        }
    }
}

/// The 54-point well a text field sits in.
struct FormFieldWell: ViewModifier {
    var trailingInset: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .type(.body)
            .padding(.leading, 18)
            .padding(.trailing, trailingInset)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(HuddlStyle.surface, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(HuddlStyle.fieldLine, lineWidth: 1.2) }
    }
}

extension View {
    func formFieldWell(trailingInset: CGFloat = 16) -> some View { modifier(FormFieldWell(trailingInset: trailingInset)) }
}

extension Text {
    /// A full-width, 44-point secondary action in a sheet, such as "Forgot password?".
    func sheetLink() -> some View {
        type(.smallStrong).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
    }
}
