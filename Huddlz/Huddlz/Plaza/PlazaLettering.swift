import CoreGraphics
import CoreText
import Foundation
import simd

/// Where people stand to spell a word.
nonisolated struct PlazaLettering {
    /// One place per person, on the ground.
    var spots: [Vec2]
    /// The ground the word covers, with a little room around it.
    var low: Vec2
    var high: Vec2

    private static let longest = 28

    /// Spells `text` inside the ground from `low` to `high`, with `most` people or fewer.
    init(_ text: String, low: Vec2, high: Vec2, most: Int) {
        let area = high - low
        let shape = area.x / max(area.y, 1)
        let lines = Self.lines(Self.legible(text), wide: shape > 4, tall: shape < 2.4)
        let widest = lines.map(\.count).max() ?? 1
        // Long words stand narrower and thinner, so their letters stay tall and open enough to read.
        let width: CGFloat = widest < 7 ? 125 : widest < 9 ? 105 : widest < 11 ? 80 : 68
        let weight: CGFloat = widest < 9 ? 900 : widest < 11 ? 720 : 520

        let measure = lines.map { CTLineGetTypographicBounds(Self.line($0, size: 100, weight: weight, width: width), nil, nil, nil) }.max() ?? 100
        let size = min(Double(area.x) * 0.98 / max(measure, 60) * 100, Double(area.y) / Double(lines.count) * (lines.count > 1 ? 1 : 1.12), 640)
        let w = Int(measure * size / 100) + 20, h = Int(size * 1.02 * Double(lines.count) + size * 0.3)
        var pixels = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeMutableBytes { bytes in
            guard let pen = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            pen.setFillColor(gray: 1, alpha: 1)
            for (i, text) in lines.enumerated() {
                let line = Self.line(text, size: size, weight: weight, width: width)
                let length = CTLineGetTypographicBounds(line, nil, nil, nil)
                pen.textPosition = CGPoint(x: (Double(w) - length) / 2, y: Double(h) - size * (0.86 + Double(i) * 0.96))
                CTLineDraw(line, pen)
            }
        }
        let inked = { (x: Float, y: Float) -> Bool in
            let (x, y) = (Int(x), Int(y))
            return x >= 0 && y >= 0 && x < w && y < h && pixels[y * w + x] > 128
        }

        var (top, bottom, left, right) = (Float(h), Float(0), Float(w), Float(0))
        for y in stride(from: Float(0), to: Float(h), by: 3) {
            for x in stride(from: Float(0), to: Float(w), by: 3) where inked(x, y) {
                (top, bottom, left, right) = (min(top, y), max(bottom, y), min(left, x), max(right, x))
            }
        }

        // Closer and closer together, until there are no more people to place.
        var found: [Vec2] = []
        var gap: Float = 25
        while gap > 8 {
            var next: [Vec2] = []
            var y = top + gap * 0.35, row = 0
            while y < bottom + 1 {
                var x = left + Float(row % 2) * gap * 0.57
                while x < Float(w) {
                    if inked(x, y) { next.append(Vec2(x, y)) }
                    x += gap * 1.14
                }
                y += gap * 0.76
                row += 1
            }
            if next.count > most { break }
            found = next
            if gap < 13 { break }
            gap *= 0.96
        }

        let shift = (low + high) / 2 - Vec2(left + right, top + bottom) / 2
        spots = found.map { $0 + shift }
        self.low = shift + Vec2(left - 26, top - 26)
        self.high = shift + Vec2(right + 26, bottom + 30)
    }

    /// A long search is spelled by its latest words, the ones being typed.
    private static func legible(_ text: String) -> String {
        guard text.count > longest else { return text }
        var words = text.split(separator: " ").map(String.init)
        var kept = String((words.popLast() ?? "").prefix(longest))
        while let word = words.last, kept.count + word.count < longest {
            kept = "\(word) \(kept)"
            words.removeLast()
        }
        return kept
    }

    private static func lines(_ text: String, wide: Bool, tall: Bool) -> [String] {
        let words = text.split(separator: " ").map(String.init)
        // One long word is easier to read broken in two, when there is height for it.
        if words.count == 1, tall, text.count > 10, let (head, tail) = broken(text) { return [head + "-", tail] }
        guard words.count > 1, !wide || text.count > 12 else { return [text] }
        return (1..<words.count)
            .map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }
            .min { ($0.map(\.count).max() ?? 0) < ($1.map(\.count).max() ?? 0) } ?? [text]
    }

    /// Breaks a word where a book would, as near the middle as it can.
    private static func broken(_ word: String) -> (String, String)? {
        let text = word as NSString, all = CFRange(location: 0, length: text.length), english = Locale(identifier: "en_US") as CFLocale
        guard CFStringIsHyphenationAvailableForLocale(english) else { return nil }
        var breaks: [Int] = [], at = text.length
        while true {
            at = CFStringGetHyphenationLocationBeforeIndex(text as CFString, at, all, 0, english, nil)
            guard at > 0 else { break }
            breaks.append(at)
        }
        guard let best = breaks.filter({ $0 > 3 && text.length - $0 > 3 }).min(by: { abs($0 * 2 - text.length) < abs($1 * 2 - text.length) }) else { return nil }
        return (text.substring(to: best), text.substring(from: best))
    }

    private static func line(_ text: String, size: Double, weight: CGFloat, width: CGFloat) -> CTLine {
        let font = Archivo.font(size: size, weight: weight, width: width)
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: kCFBooleanTrue!] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes)!)
    }
}
