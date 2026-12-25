import CoreGraphics
import Foundation

/// Finds a colour in album artwork that is bright enough to read on black.
public enum ArtworkTint {
    public struct RGB: Equatable, Sendable {
        public var red, green, blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        public static let white = RGB(red: 1, green: 1, blue: 1)

        /// WCAG contrast against black, from 1 to 21.
        public var contrastOnBlack: Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow24((v + 0.055) / 1.055) }
            return (0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue) + 0.05) / 0.05
        }

        private func pow24(_ v: Double) -> Double { pow(v, 2.4) }

        func mixedWithWhite(_ amount: Double) -> RGB {
            RGB(red: red + (1 - red) * amount, green: green + (1 - green) * amount, blue: blue + (1 - blue) * amount)
        }
    }

    /// The most present vivid colour, or white for artwork with no real colour.
    public static func tint(for image: CGImage, minimumContrast: Double = 6) -> RGB {
        // A tiny copy is enough to judge colour, and keeps this far below a millisecond.
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return .white }

        // Group by hue, so one strong colour is not averaged into grey by its opposite.
        var groups = [(weight: Double, red: Double, green: Double, blue: Double)](repeating: (0, 0, 0, 0), count: 12)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let high = max(r, g, b), low = min(r, g, b), range = high - low
            guard high > 0.12, range / high > 0.18 else { continue }
            var hue = switch high {
            case r: (g - b) / range
            case g: (b - r) / range + 2
            default: (r - g) / range + 4
            }
            if hue < 0 { hue += 6 }
            // Vivid, bright pixels count for far more than large dark areas.
            let weight = range * high * high
            let index = min(Int(hue * 2), 11)
            groups[index].weight += weight
            groups[index].red += r * weight
            groups[index].green += g * weight
            groups[index].blue += b * weight
        }
        // Ignore a few stray coloured pixels in an otherwise grey picture.
        guard let best = groups.max(by: { $0.weight < $1.weight }), best.weight > Double(side * side) * 0.004 else {
            return .white
        }

        let average = (red: best.red / best.weight, green: best.green / best.weight, blue: best.blue / best.weight)
        // Brighten first, which keeps the colour strong, and only then add white.
        let peak = max(average.red, average.green, average.blue)
        let colour = RGB(red: average.red / peak, green: average.green / peak, blue: average.blue / peak)
        return readable(colour, minimumContrast: minimumContrast)
    }

    /// Lightens a colour only as far as it needs to be read on black.
    public static func readable(_ colour: RGB, minimumContrast: Double = 6) -> RGB {
        var amount = 0.0
        while colour.mixedWithWhite(amount).contrastOnBlack < minimumContrast, amount < 1 { amount += 0.05 }
        return colour.mixedWithWhite(min(amount, 1))
    }
}
