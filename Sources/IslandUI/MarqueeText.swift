import SwiftUI

/// One line of text that scrolls only if it does not fit. Core Animation moves it, so the
/// app does no work while it scrolls. It pauses at the start of each pass to be read.
struct MarqueeText: View {
    let text: String
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    init(_ text: String, size: CGFloat, weight: Font.Weight) {
        self.text = text
        self.size = size
        self.weight = weight
    }

    var body: some View {
        let label = Text(text).font(.system(size: size, weight: weight)).lineLimit(1)
        if reduceMotion || isStatic {
            label
        } else {
            ViewThatFits(in: .horizontal) {
                label.fixedSize()
                MarqueeLayer(text: text, font: .systemFont(ofSize: size, weight: weight == .semibold ? .semibold : .regular))
                    .frame(height: ceil(size * 1.25))
                    .accessibilityElement()
                    .accessibilityLabel(text)
            }
        }
    }
}

private struct MarqueeLayer: NSViewRepresentable {
    let text: String
    let font: NSFont

    func makeNSView(context: Context) -> MarqueeView { MarqueeView() }
    func updateNSView(_ view: MarqueeView, context: Context) { view.update(text: text, font: font) }

    final class MarqueeView: NSView {
        private let strip = CALayer()
        private let fade = CAGradientLayer()
        private let copies = [CATextLayer(), CATextLayer()]
        private var shown: (text: String, width: CGFloat)?
        private var content = ("", NSFont.systemFont(ofSize: 13))

        private static let gap: CGFloat = 36
        private static let speed: CGFloat = 28
        private static let rest = 2.5

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            copies.forEach(strip.addSublayer)
            layer?.addSublayer(strip)
            fade.startPoint = CGPoint(x: 0, y: 0.5)
            fade.endPoint = CGPoint(x: 1, y: 0.5)
            fade.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
            layer?.mask = fade
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        func update(text: String, font: NSFont) {
            content = (text, font)
            needsLayout = true
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            shown = nil
            needsLayout = true
        }

        override func layout() {
            super.layout()
            guard bounds.width > 0, shown?.text != content.0 || shown?.width != bounds.width else { return }
            shown = (content.0, bounds.width)
            let string = NSAttributedString(string: content.0, attributes: [.font: content.1, .foregroundColor: NSColor.white])
            let width = ceil(string.size().width), distance = width + Self.gap

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (i, copy) in copies.enumerated() {
                copy.string = string
                copy.contentsScale = window?.backingScaleFactor ?? 2
                copy.frame = CGRect(x: CGFloat(i) * distance, y: 0, width: width + 1, height: bounds.height)
            }
            fade.frame = bounds
            fade.locations = [0, NSNumber(value: Double(1 - min(18 / bounds.width, 0.5))), 1]
            CATransaction.commit()

            strip.removeAnimation(forKey: "scroll")
            let travel = Double(distance / Self.speed), total = travel + Self.rest
            let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
            animation.values = [0, 0, -distance]
            animation.keyTimes = [0, NSNumber(value: Self.rest / total), 1]
            animation.duration = total
            animation.repeatCount = .infinity
            strip.add(animation, forKey: "scroll")
        }
    }
}
