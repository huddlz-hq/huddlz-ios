import SwiftUI

/// A group's house. The lights are on when something is coming up; a cat sleeps out front when it is quiet.
/// It repeats what the words beside it say, so VoiceOver skips it.
struct HouseView: View {
    let plan: HousePlan
    var name = ""
    var isLit = false
    var isQuiet = false
    /// You live here, or at least belong.
    var isYours = false
    var showsTree = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(groupID: String, name: String = "", isLit: Bool = false, isQuiet: Bool = false, isYours: Bool = false, showsTree: Bool = true) {
        plan = HousePlan(groupID: groupID)
        (self.name, self.isLit, self.isQuiet, self.isYours, self.showsTree) = (name, isLit, isQuiet, isYours, showsTree)
    }

    var body: some View {
        HousePaper { canvas in draw(&canvas) }
        .overlay { if isLit, !reduceMotion { Smoke() } }
        .overlay { if isYours { You() } }
        .aspectRatio(220 / 344, contentMode: .fit)
        .animation(.easeInOut(duration: 0.4), value: isLit)
        .accessibilityHidden(true)
    }

    // MARK: Drawing, in the website's 220 by 340 units

    private var wall: Color { Color(hex: plan.paint.wall) }
    private var roof: Color { Color(hex: plan.paint.roof) }
    private var trim: Color { Color(hex: plan.paint.trim) }

    private func draw(_ canvas: inout GraphicsContext) {
        if isLit {
            canvas.drawLayer { glow in
                glow.addFilter(.blur(radius: 18))
                glow.fill(Path(ellipseIn: CGRect(x: 14, y: 120, width: 184, height: 184)), with: .color(Color(hex: 0xFFF1A0).opacity(0.55)))
            }
        }
        if showsTree { tree(canvas) }
        switch plan.shape {
        case .gable:
            fill("M150 128V72h20v56z", roof, canvas); fill("M34 138h152v162H34z", wall, canvas); shade("M146 138h40v162h-40z", canvas)
            fill("m16 144 94-86 94 86z", roof, canvas)
            pane(97, 92, 26, 26, 13, canvas); pane(54, 160, 34, 38, 3, canvas); pane(132, 160, 34, 38, 3, canvas); pane(54, 228, 46, 40, 3, canvas)
            door(126, 226, 40, 74, canvas)
        case .shop:
            fill("M152 124V76h20v48z", roof, canvas); fill("M28 124h164v176H28z", wall, canvas); shade("M150 124h42v176h-42z", canvas)
            fill("M20 110h180v18H20z", roof, canvas)
            pane(44, 144, 30, 36, 3, canvas); pane(95, 144, 30, 36, 3, canvas); pane(146, 144, 30, 36, 3, canvas); pane(42, 228, 82, 48, 3, canvas)
            door(142, 226, 36, 74, canvas)
            fill("M32 198h156l8 22H24z", trim, canvas)
            fill("M32 198h19l-4 22H24zm38 0h19l-2 22H66zm38 0h20l1 22h-22zm39 0h19l4 22h-21z", roof, canvas)
        case .tall:
            fill("M152 80V46h18v34z", roof, canvas); fill("M56 100h112v200H56z", wall, canvas); shade("M138 100h30v200h-30z", canvas)
            fill("m48 104 14-46q50-14 100 0l14 46z", roof, canvas)
            pane(98, 70, 26, 26, 12, canvas)
            for (x, y) in [(72, 120), (122, 120), (72, 178), (122, 178)] as [(CGFloat, CGFloat)] { pane(x, y, 30, 36, 3, canvas) }
            pane(72, 238, 30, 34, 3, canvas); door(120, 232, 34, 68, canvas)
        case .barn:
            fill("M152 120V76h18v44z", roof, canvas); fill("M34 300V162l16-46 60-40 60 40 16 46v138z", wall, canvas)
            shade("m146 100 24 16 16 46v138h-40z", canvas)
            fill("m22 164 20-54 68-46 68 46 20 54-13 4-18-50-57-38-57 38-18 50z", roof, canvas)
            pane(94, 112, 32, 34, 3, canvas); pane(46, 190, 28, 34, 3, canvas); pane(146, 190, 28, 34, 3, canvas); door(88, 214, 46, 86, canvas)
        case .cottage:
            fill("M150 130V74h20v56z", roof, canvas); fill("M30 188h160v112H30z", wall, canvas); shade("M150 188h40v112h-40z", canvas)
            fill("M12 200q22-88 98-96 76 8 98 96-98-18-196 0z", roof, canvas)
            pane(95, 134, 30, 34, 14, canvas); pane(46, 218, 36, 38, 14, canvas); pane(142, 218, 34, 38, 14, canvas); door(94, 222, 36, 78, canvas)
        case .cabin:
            fill("M152 170V74h20v96z", roof, canvas); fill("m110 74 86 226H24z", wall, canvas); shade("m110 74 86 226h-54z", canvas)
            fill("m110 44 102 256h-20L110 92 28 300H8z", roof, canvas)
            pane(95, 142, 30, 34, 3, canvas); pane(62, 226, 34, 38, 3, canvas); door(114, 220, 38, 80, canvas)
        }
        if !name.isEmpty { sign(canvas) }
        if isQuiet { cat(canvas) }
    }

    private func fill(_ outline: String, _ color: Color, _ canvas: GraphicsContext) { canvas.fill(Path(outline: outline), with: .color(color)) }
    private func shade(_ outline: String, _ canvas: GraphicsContext) { fill(outline, Color(hex: 0x120A02).opacity(0.22), canvas) }

    private func pane(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ canvas: GraphicsContext) {
        canvas.fill(Path(roundedRect: CGRect(x: x - 3, y: y - 3, width: w + 6, height: h + 6), cornerRadius: r + 2), with: .color(trim))
        canvas.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(Color(hex: isLit ? 0xFFEC8F : 0x241C3A)))
        var bars = Path()
        bars.move(to: CGPoint(x: x + w / 2, y: y)); bars.addLine(to: CGPoint(x: x + w / 2, y: y + h))
        bars.move(to: CGPoint(x: x, y: y + h / 2)); bars.addLine(to: CGPoint(x: x + w, y: y + h / 2))
        canvas.stroke(bars, with: .color(trim), lineWidth: 2.5)
    }

    private func door(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ canvas: GraphicsContext) {
        canvas.fill(Path(roundedRect: CGRect(x: x - 4, y: y - 4, width: w + 8, height: h + 4), cornerRadius: 6), with: .color(trim))
        canvas.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: 4), with: .color(roof))
        canvas.fill(Path(ellipseIn: CGRect(x: x + w - 9.8, y: y + h / 2 + 1.2, width: 5.6, height: 5.6)), with: .color(trim))
    }

    private func tree(_ canvas: GraphicsContext) {
        canvas.stroke(Path(outline: "M204 300v-60m0 28 11-14m-11 4-10-12"), with: .color(Color(hex: 0x5B3622)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        canvas.fill(Path(ellipseIn: CGRect(x: 185, y: 213, width: 38, height: 38)), with: .color(Color(hex: 0x1F9A5D)))
        canvas.fill(Path(ellipseIn: CGRect(x: 182, y: 234, width: 24, height: 24)), with: .color(Color(hex: 0x2BAB70)))
    }

    private func sign(_ canvas: GraphicsContext) {
        let circle = Path(ellipseIn: CGRect(x: 175, y: 187, width: 42, height: 42))
        canvas.fill(circle, with: .color(HuddlStyle.ink))
        canvas.stroke(circle, with: .color(.white), lineWidth: 3)
        let initials = name.split { !$0.isLetter && !$0.isNumber }.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        canvas.draw(Text(initials).font(Font(Archivo.font(size: 17, weight: 800, width: 104))).foregroundStyle(HuddlStyle.picked), at: CGPoint(x: 196, y: 208))
    }

    private func cat(_ canvas: GraphicsContext) {
        let orange = GraphicsContext.Shading.color(Color(hex: 0xF08A24))
        canvas.fill(Path(ellipseIn: CGRect(x: 47, y: 290, width: 38, height: 19)), with: orange)
        canvas.fill(Path(ellipseIn: CGRect(x: 40, y: 293, width: 19, height: 16)), with: orange)
        canvas.fill(Path(outline: "M42 300l1-16 6 6h3l6-6v16z"), with: orange)
        for (spot, size) in [(CGPoint(x: 32, y: 278), 15), (CGPoint(x: 21, y: 264), 20)] as [(CGPoint, CGFloat)] {
            canvas.draw(Text("z").font(Font(Archivo.font(size: size, weight: 800, width: 104))).foregroundStyle(HuddlStyle.onGround), at: spot)
        }
    }
}

/// Paper a little larger than the house, so its glow and smoke can spill past the edges.
private struct HousePaper: View {
    let draw: (inout GraphicsContext) -> Void

    var body: some View {
        GeometryReader { lot in
            let scale = min(lot.size.width / 220, lot.size.height / 344), spill = 40 * scale
            Canvas { canvas, _ in
                canvas.translateBy(x: spill + (lot.size.width - 220 * scale) / 2, y: spill + lot.size.height - 344 * scale)
                canvas.scaleBy(x: scale, y: scale)
                draw(&canvas)
            }
            .frame(width: lot.size.width + spill * 2, height: lot.size.height + spill * 2)
            .offset(x: -spill, y: -spill)
        }
    }
}

/// Three puffs from the chimney, over and over.
private struct Smoke: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24)) { clock in
            let time = clock.date.timeIntervalSinceReferenceDate
            HousePaper { canvas in
                for puff in 0..<3 {
                    let t = ((time + Double(puff) * 1.4) / 4.2).truncatingRemainder(dividingBy: 1)
                    let r = 8 * (0.4 + 1.5 * t)
                    let spot = CGPoint(x: 162 + 22 * t, y: 68 - 64 * t)
                    canvas.fill(Path(ellipseIn: CGRect(x: spot.x - r, y: spot.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(min(t / 0.15, 1) * (1 - t) * 0.8)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// You, out front in turquoise, waving for a moment.
private struct You: View {
    @State private var waves = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { lot in
            let unit = lot.size.width / 220 * 1.45
            ZStack {
                Path(outline: "M-4-14V0M4-14V0").stroke(HuddlStyle.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                Group {
                    Path(outline: "M7-27l8-14").stroke(HuddlStyle.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    Path(ellipseIn: CGRect(x: 12.5, y: -46.5, width: 7, height: 7)).fill(Color(hex: 0xC98A5A))
                }
                .rotationEffect(.degrees(waves ? 20 : -12), anchor: UnitPoint(x: 0.1, y: -0.4))
                Path(roundedRect: CGRect(x: -8.5, y: -33, width: 17, height: 22), cornerRadius: 7.5).fill(HuddlStyle.you)
                Path(ellipseIn: CGRect(x: -7, y: -47, width: 14, height: 14)).fill(Color(hex: 0xC98A5A))
                Path(outline: "M-7-41q0-8 7-8 7 0 7 8-7-4-14 0z").fill(Color(hex: 0x1D1310))
            }
            .frame(width: 1, height: 1, alignment: .topLeading)
            .scaleEffect(unit, anchor: .topLeading)
            .offset(x: lot.size.width * 112 / 220, y: lot.size.height * 336 / 344)
        }
        .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.28).repeatCount(7, autoreverses: true)) { waves = true }
        }
        .allowsHitTesting(false)
    }
}

extension Path {
    /// Reads the small outlines the website's houses are drawn with: moves, lines and simple curves.
    init(outline: String) {
        self.init()
        var numbers: [CGFloat] = []
        var command: Character = "M"
        var at = CGPoint.zero, start = CGPoint.zero
        var digits = ""

        func takeNumber() {
            if let number = Double(digits) { numbers.append(number) }
            digits = ""
        }
        func draw(_ path: inout Path) {
            takeNumber()
            let relative = command.isLowercase, from = { (x: CGFloat, y: CGFloat) in relative ? CGPoint(x: at.x + x, y: at.y + y) : CGPoint(x: x, y: y) }
            switch command.lowercased() {
            case "z":
                path.closeSubpath()
                at = start
            case "h": for x in numbers { at.x = relative ? at.x + x : x; path.addLine(to: at) }
            case "v": for y in numbers { at.y = relative ? at.y + y : y; path.addLine(to: at) }
            case "q":
                for i in stride(from: 0, to: numbers.count - 3, by: 4) {
                    let bend = from(numbers[i], numbers[i + 1]), end = from(numbers[i + 2], numbers[i + 3])
                    path.addQuadCurve(to: end, control: bend)
                    at = end
                }
            default:
                for i in stride(from: 0, to: numbers.count - 1, by: 2) {
                    at = from(numbers[i], numbers[i + 1])
                    if i == 0, command.lowercased() == "m" { path.move(to: at); start = at } else { path.addLine(to: at) }
                }
            }
            numbers = []
        }
        for character in outline {
            switch character {
            case "-":
                takeNumber()
                digits = "-"
            case "0"..."9", ".": digits.append(character)
            case " ", ",": takeNumber()
            default:
                if command != "M" || !numbers.isEmpty || !digits.isEmpty { draw(&self) }
                command = character
            }
        }
        draw(&self)
    }
}
