import AppKit
import IslandCore
import IslandUI
import NotchGeometry
import SwiftUI

/// Measures the contrast of every text band in the open player from its real pixels.
enum ContrastCheck {
    private static let bands: [(String, CGRect)] = [
        ("title", CGRect(x: 108, y: 45, width: 90, height: 18)),
        ("artist", CGRect(x: 108, y: 66, width: 110, height: 14)),
        ("time", CGRect(x: 22, y: 107, width: 24, height: 12)),
    ]

    static func run() -> Int {
        let housing = Housing(kind: .physicalNotch, rect: CGRect(x: 0, y: 0, width: 179, height: 32))
        let shape = IslandLayout(housing: housing).shape(for: IslandDesign.extent(for: .expanded, .player))
        let model = IslandModel(shape: shape, housing: housing)
        model.presentation = .expanded
        model.activities = [SampleContent.music]
        model.selected = SampleContent.music
        model.media[SampleContent.music.id] = SampleContent.media

        let view = IslandView(model: model)
            .frame(width: shape.size.width, height: shape.size.height)
            .environment(\.isStaticRender, true)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else { print("FAIL could not measure contrast"); return 1 }
        let bitmap = NSBitmapImageRep(cgImage: image)

        var failures = cameraFailures()
        for (name, band) in bands {
            var low = 1.0, high = 0.0
            for y in Int(band.minY * 2)..<Int(band.maxY * 2) {
                for x in Int(band.minX * 2)..<Int(band.maxX * 2) {
                    guard let value = bitmap.colorAt(x: x, y: y).map(luminance) else { continue }
                    low = min(low, value)
                    high = max(high, value)
                }
            }
            let ratio = (high + 0.05) / (low + 0.05)
            if ratio < 4.5 { failures += 1 }
            print(ratio < 4.5 ? "FAIL" : "PASS", "\(name) contrast", String(format: "%.1f:1", ratio))
        }
        return failures
    }

    /// Nothing may be drawn where the camera is, because nobody could see it.
    private static func cameraFailures() -> Int {
        let housing = Housing(kind: .physicalNotch, rect: CGRect(x: 0, y: 0, width: 179, height: 32))
        let cases: [(String, Presentation, Bool, Bool, TransientEvent?)] = [
            ("music", .compact, true, false, nil), ("music and a meeting", .compact, true, true, nil),
            ("a meeting", .compact, false, true, nil), ("new song", .peek, true, false, nil),
            ("volume", .transient, true, false, SampleContent.volume(0.5)), ("opened", .expanded, true, true, nil),
            ("opened with volume", .expanded, true, true, SampleContent.volume(0.5)), ("opened without music", .expanded, false, false, nil), ("calendar", .expanded, false, true, nil),
        ]
        var failures = 0
        for (name, presentation, music, meeting, event) in cases {
            let extent = IslandDesign.extent(for: presentation, ContentTraits(
                hasMeter: music, showsTwo: music && meeting, panel: music ? .player : .calendar
            ))
            let shape = IslandLayout(housing: housing).shape(for: extent)
            let model = IslandModel(shape: shape, housing: housing)
            model.presentation = presentation
            model.activities = (music ? [SampleContent.music] : []) + (meeting ? [SampleContent.meeting] : [])
            model.selected = model.activities.first
            model.companion = model.activities.count > 1 ? model.activities[1] : nil
            model.transient = event
            if music { model.media[SampleContent.music.id] = SampleContent.media }
            model.calendar = SampleContent.calendar()
            let renderer = ImageRenderer(content: IslandView(model: model)
                .frame(width: shape.size.width, height: shape.size.height).environment(\.isStaticRender, true))
            guard let image = renderer.cgImage else { failures += 1; continue }
            let bitmap = NSBitmapImageRep(cgImage: image)
            let left = Int((shape.size.width - housing.rect.width) / 2) + 1
            var lit = 0
            for y in 0..<Int(housing.rect.height) {
                for x in left..<(left + Int(housing.rect.width) - 2) where (bitmap.colorAt(x: x, y: y).map(luminance) ?? 1) > 0.002 { lit += 1 }
            }
            if lit > 0 { failures += 1 }
            print(lit > 0 ? "FAIL" : "PASS", "\(name): nothing hidden behind the camera", lit > 0 ? "- \(lit) lit pixels" : "")
        }
        return failures
    }

    private static func luminance(_ color: NSColor) -> Double {
        guard let c = color.usingColorSpace(.sRGB) else { return 0 }
        func linear(_ v: CGFloat) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }
}
