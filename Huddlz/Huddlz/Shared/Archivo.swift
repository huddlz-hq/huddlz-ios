import CoreText
import Foundation

/// The huddlz typeface, in any weight and width. One variable font file holds them all.
nonisolated enum Archivo {
    private static let weightAxis = 0x7767_6874, widthAxis = 0x7764_7468 // 'wght' and 'wdth'

    static func font(size: CGFloat, weight: CGFloat, width: CGFloat) -> CTFont {
        let attributes = [
            kCTFontNameAttribute: "Archivo-SemiBold",
            kCTFontVariationAttribute: [weightAxis: weight, widthAxis: width],
        ] as CFDictionary
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes), size, nil)
    }
}
