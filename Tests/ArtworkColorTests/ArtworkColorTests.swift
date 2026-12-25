import CoreGraphics
import Testing
@testable import ArtworkColor

/// A picture made of equal vertical stripes.
private func stripes(_ colors: [(CGFloat, CGFloat, CGFloat)]) -> CGImage {
    let size = 120, width = size / colors.count
    let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    for (i, c) in colors.enumerated() {
        context.setFillColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        context.fill(CGRect(x: i * width, y: 0, width: width, height: size))
    }
    return context.makeImage()!
}

@Suite struct ArtworkTintTests {
    @Test func keepsTheHueOfVividArtwork() {
        let tint = ArtworkTint.tint(for: stripes([(0.9, 0.1, 0.1)]))
        #expect(tint.red > tint.green && tint.red > tint.blue)
    }

    @Test(arguments: [(0.02, 0.02, 0.3), (0.3, 0, 0), (0, 0.2, 0.05), (0.9, 0.9, 0.1), (0.2, 0, 0.3)] as [(CGFloat, CGFloat, CGFloat)])
    func isAlwaysReadableOnBlack(color: (CGFloat, CGFloat, CGFloat)) {
        #expect(ArtworkTint.tint(for: stripes([color])).contrastOnBlack >= 6)
    }

    @Test func colourlessArtworkGivesWhite() {
        for grey in [0, 0.5, 1] as [CGFloat] {
            #expect(ArtworkTint.tint(for: stripes([(grey, grey, grey)])) == .white)
        }
    }

    @Test func oppositeColoursAreNotAveragedIntoGrey() {
        let tint = ArtworkTint.tint(for: stripes([(1, 0.1, 0.1), (0.1, 1, 1), (1, 0.1, 0.1)]))
        #expect(tint.red - min(tint.green, tint.blue) > 0.3)
    }

    @Test func survivesATinyPicture() {
        #expect(ArtworkTint.tint(for: stripes([(0, 0, 1)]).cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1))!).contrastOnBlack >= 6)
    }
}
