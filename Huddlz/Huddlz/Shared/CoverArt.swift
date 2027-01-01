import SwiftUI

/// A huddl's or group's picture. Without one, the plaza's crowd poses for it.
struct CoverArt: View {
    let name: String
    let url: URL?
    var group = ""
    /// Bigger pictures get more people.
    var isSmall = false

    var body: some View {
        Color.clear.overlay {
            AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    PlazaStill(name: name, group: group, isSmall: isSmall)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A picture of the crowd doing whatever the name suggests. The same name always gets the same picture.
struct PlazaStill: View {
    let name: String
    var group = ""
    var isSmall = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var picture: CGImage?

    var body: some View {
        ZStack {
            HuddlStyle.ground
            if let picture {
                Image(decorative: picture, scale: 1).resizable().scaledToFill().transition(.opacity)
            }
        }
        .task(id: Request(name: name, group: group, dark: colorScheme == .dark)) {
            let kind = PlazaKind.about(name, group: group) ?? .chat
            let next = await PlazaPhotographer.shared.picture(of: kind, name: name, hour: colorScheme == .dark ? .night : .day, isSmall: isSmall)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { picture = next }
        }
    }

    private struct Request: Equatable { let name, group: String; let dark: Bool }
}

/// Takes the crowd's pictures, and keeps them.
@MainActor
final class PlazaPhotographer {
    static let shared = PlazaPhotographer()

    private let album = NSCache<NSString, CGImage>()

    private init() { album.countLimit = 60 }

    func picture(of kind: PlazaKind, name: String, hour: PlazaHour, isSmall: Bool) async -> CGImage? {
        // Names differ in who shows up, so a few variations of each scene are plenty.
        let look = name.unicodeScalars.reduce(UInt64(5)) { $0 &* 31 &+ UInt64($1.value) } % 7
        let key = "\(kind.rawValue) \(look) \(hour) \(isSmall)" as NSString
        if let ready = album.object(forKey: key) { return ready }
        let plaza = Plaza(people: isSmall ? 26 : 48, strollers: 0, seed: look + 11)
        let size = isSmall ? CGSize(width: 120, height: 120) : CGSize(width: 400, height: 250)
        plaza.hour = hour
        plaza.isCloseUp = true
        plaza.fit(size, stage: CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.04, dy: size.height * 0.06))
        plaza.perform(.scene(kind, people: isSmall ? min(12, kind.usualCrowd) : kind.usualCrowd))
        plaza.settle()
        let scale = isSmall ? 2.5 : 3.0
        guard let picture = await PlazaRenderer.shared?.still(of: plaza, pixels: CGSize(width: size.width * scale, height: size.height * scale)) else { return nil }
        album.setObject(picture, forKey: key)
        return picture
    }
}

/// Keeps the clock and the bar's buttons readable over any cover, day or night.
struct ClockShade: View {
    /// The crowd's own pictures fade into the ground they stand on.
    var isCrowd = false
    /// Live crowds follow the evening. Pictures of one don’t.
    var isLive = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let ground = isLive ? HuddlStyle.plazaGround(colorScheme) : HuddlStyle.ground
        let shade: [Color] = isCrowd ? [ground, ground.opacity(0.9), ground.opacity(0)]
            : isDark ? [.black.opacity(0.62), .black.opacity(0.4), .clear] : [.white.opacity(0.78), .white.opacity(0.5), .clear]
        LinearGradient(colors: shade, startPoint: .top, endPoint: .bottom)
            .frame(height: isDark && !isCrowd ? 170 : 104)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Keeps pictures from running under the clock once a page has scrolled past its cover.
struct ClockGround: View {
    let isShown: Bool

    var body: some View {
        GeometryReader { screen in
            LinearGradient(stops: [.init(color: HuddlStyle.background, location: 0), .init(color: HuddlStyle.background.opacity(0.9), location: 0.75), .init(color: HuddlStyle.background.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: screen.safeAreaInsets.top + 12)
                .ignoresSafeArea()
        }
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The month over the day on a sunflower tile, like a page from a wall calendar.
struct DateStamp: View {
    let date: Date
    let timeZone: TimeZone
    var size: CGFloat = 54
    var background = HuddlStyle.picked

    var body: some View {
        VStack(spacing: -1) {
            Text(date.formatted(style.month(.abbreviated)).uppercased())
                .font(Font(Archivo.font(size: size * 0.215, weight: 800, width: 105)))
                .tracking(0.4)
            Text(date.formatted(style.day()))
                .font(Font(Archivo.font(size: size * 0.46, weight: 850, width: 112)))
        }
        .foregroundStyle(HuddlStyle.ink)
        .frame(width: size, height: size * 1.06)
        .background(background, in: .rect(cornerRadius: size * 0.26))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(style.month(.abbreviated).day()))
    }

    private var style: Date.FormatStyle {
        var style = Date.FormatStyle()
        style.timeZone = timeZone
        return style
    }
}

/// Someone's photo, or their initials on a coat color from the plaza.
struct PersonAvatar: View {
    let name: String
    let url: URL?
    var size: CGFloat = 40

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            let (fill, ink) = coat
            Text(initials)
                .font(Font(Archivo.font(size: size * 0.35, weight: 800, width: 104)))
                .foregroundStyle(ink)
                .frame(width: size, height: size)
                .background(fill)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }

    private var initials: String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    private var coat: (Color, Color) {
        let coats: [(UInt32, UInt32)] = [(0xFF4B3E, 0x1B1503), (0x2747D9, 0xFFFFFF), (0xFF7AB8, 0x1B1503), (0x0F7A52, 0xFFFFFF), (0x7B45D6, 0xFFFFFF), (0xFF8A1F, 0x1B1503)]
        let (fill, ink) = coats[name.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 9973 } % coats.count]
        return (Color(hex: fill), Color(hex: ink))
    }
}

/// You: your photo, or your initials in the turquoise of your coat on the plaza.
struct AccountAvatar: View {
    let user: AccountUser
    var size: CGFloat = 64

    var body: some View {
        let name = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let initials = name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined()
        AsyncImage(url: user.avatarURL) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Text(initials.isEmpty ? String(user.email.prefix(1)).uppercased() : initials.uppercased())
                .font(Font(Archivo.font(size: size * 0.37, weight: 850, width: 110)))
                .foregroundStyle(HuddlStyle.ink)
                .frame(width: size, height: size)
                .background(HuddlStyle.you)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}
