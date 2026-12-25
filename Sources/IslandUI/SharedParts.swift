import IslandCore
import NotchGeometry
import SwiftUI

/// SwiftUI's `State`, named by its type. In the macOS 27 SDK `@State` and `@Entry` are macros
/// whose plugin only comes with Xcode, and this also has to build with the Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

extension EnvironmentValues {
    private struct StaticRenderKey: EnvironmentKey {
        nonisolated static let defaultValue = false
    }

    /// True when drawing into a picture, where glass and running animations cannot appear.
    public var isStaticRender: Bool {
        get { self[StaticRenderKey.self] }
        set { self[StaticRenderKey.self] = newValue }
    }
}

nonisolated struct IslandShape: Shape {
    var spec: IslandShapeSpec

    typealias Corners = AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>
    var animatableData: AnimatablePair<CGSize.AnimatableData, Corners> {
        get {
            AnimatablePair(
                spec.size.animatableData,
                AnimatablePair(spec.flare, AnimatablePair(spec.topRadius, spec.bottomRadius))
            )
        }
        set {
            spec.size.animatableData = newValue.first
            spec.flare = newValue.second.first
            spec.topRadius = newValue.second.second.first
            spec.bottomRadius = newValue.second.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path(IslandOutline.path(spec, midX: rect.midX))
    }
}

/// The lower contour of the island, used as a line to draw levels on.
nonisolated struct LowerEdge: Shape {
    var spec: IslandShapeSpec
    var inset: CGFloat

    var animatableData: AnimatablePair<IslandShape.AnimatableData, CGFloat> {
        get { AnimatablePair(IslandShape(spec: spec).animatableData, inset) }
        set {
            var shape = IslandShape(spec: spec)
            shape.animatableData = newValue.first
            spec = shape.spec
            inset = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path(IslandOutline.lowerEdge(spec, midX: rect.midX, inset: inset))
    }
}

extension ShapeStyle where Self == Color {
    /// Secondary text. Stronger than the system's, which is too faint at these sizes.
    static var quiet: Color { Color.primary.opacity(0.82) }
}

struct ArtworkView: View {
    let media: MediaContent
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        ZStack {
            Rectangle().fill(Color(white: 0.16))
            if let artwork = media.artwork {
                artwork.resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .id(media.artworkKey)
                    .transition(.opacity)
            } else {
                Image(systemName: media.isLive ? "dot.radiowaves.left.and.right" : "music.note")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(.quiet)
            }
        }
        .animation(.smooth(duration: 0.35), value: media.artworkKey)
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
}

struct TransportControls: View {
    let media: MediaContent
    let send: ((MediaCommand) -> Void)?

    static let interval: TimeInterval = 15

    var body: some View {
        HStack(spacing: 8) {
            if let isShuffled = media.isShuffled {
                mode("Shuffle", "shuffle", isOn: isShuffled, .toggleShuffle)
            }
            if media.skipsByInterval {
                button("Back 15 seconds", "gobackward.15", 17, .skip(-Self.interval), enabled: media.canSeek)
            } else {
                button("Previous", "backward.fill", 14.5, .previous, enabled: media.canSkipTracks)
            }
            button(media.isPlaying ? "Pause" : "Play", media.isPlaying ? "pause.fill" : "play.fill", 20.5, .togglePlayPause)
                .padding(.horizontal, 4)
            if media.skipsByInterval {
                button("Forward 15 seconds", "goforward.15", 17, .skip(Self.interval), enabled: media.canSeek)
            } else {
                button("Next", "forward.fill", 14.5, .next, enabled: media.canSkipTracks)
            }
            if let repeatMode = media.repeatMode {
                mode("Repeat", repeatMode == .one ? "repeat.1" : "repeat", isOn: repeatMode != .off, .cycleRepeat)
            }
        }
    }

    private func button(_ label: String, _ symbol: String, _ size: CGFloat, _ command: MediaCommand, enabled: Bool = true) -> some View {
        Button { send?(command) } label: {
            Image(systemName: symbol)
                .font(.system(size: size))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    private func mode(_ label: String, _ symbol: String, isOn: Bool, _ command: MediaCommand) -> some View {
        Button { send?(command) } label: {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isOn ? media.tint : Color.white.opacity(0.5))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24, height: 30)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// Answers the pointer: a faint shape while it is over the button, and a slight shrink on a press.
struct PressStyle: ButtonStyle {
    enum Highlight { case circle, rounded, dim }
    var highlight = Highlight.circle

    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, highlight: highlight)
    }
}

private struct PressBody: View {
    let configuration: ButtonStyleConfiguration
    let highlight: PressStyle.Highlight
    @ViewState private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isLit = isHovering && isEnabled
        configuration.label
            .background {
                switch highlight {
                case .circle: Circle().fill(.white.opacity(isLit ? IslandDesign.highlight : 0))
                case .rounded: RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(isLit ? IslandDesign.highlight : 0)).padding(.horizontal, -5).padding(.vertical, -2)
                case .dim: EmptyView()
                }
            }
            .opacity(configuration.isPressed ? 0.6 : highlight == .dim && isLit ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.88 : 1)
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Bars that move while music plays. Core Animation runs them, so the app itself does no work.
struct WaveformView: View {
    let isPlaying: Bool
    let color: Color
    var isStill = false
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let rest: [CGFloat] = [0.45, 0.9, 0.6, 0.75]

    var body: some View {
        Group {
            if isStatic || reduceMotion || isStill {
                HStack(spacing: 2) {
                    ForEach(Self.rest.indices, id: \.self) { i in
                        Capsule().fill(color).frame(width: 2.5, height: isPlaying ? 14 * Self.rest[i] : 2.5)
                    }
                }
            } else {
                WaveformLayer(isPlaying: isPlaying, color: NSColor(color).cgColor)
            }
        }
        .frame(width: 16, height: 14)
        .accessibilityHidden(true)
    }
}

private struct WaveformLayer: NSViewRepresentable {
    let isPlaying: Bool
    let color: CGColor

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ view: BarsView, context: Context) { view.update(isPlaying: isPlaying, color: color) }

    final class BarsView: NSView {
        private let bars = WaveformView.rest.map { _ in CALayer() }
        private var isPlaying: Bool?

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            for (i, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: 2.5, height: 14)
                bar.position = CGPoint(x: 1.25 + CGFloat(i) * 4.5, y: 7)
                bar.cornerRadius = 1.25
                layer?.addSublayer(bar)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        func update(isPlaying: Bool, color: CGColor) {
            bars.forEach { $0.backgroundColor = color }
            guard isPlaying != self.isPlaying else { return }
            self.isPlaying = isPlaying
            for (i, bar) in bars.enumerated() {
                bar.removeAnimation(forKey: "level")
                bar.bounds.size.height = isPlaying ? 14 * WaveformView.rest[i] : 2.5
                guard isPlaying else { continue }
                let animation = CAKeyframeAnimation(keyPath: "bounds.size.height")
                let peak = 14 * WaveformView.rest[i]
                animation.values = [peak, peak * 0.35, peak * 0.8, peak * 0.25, peak]
                animation.duration = 0.9 + Double(i) * 0.17
                animation.repeatCount = .infinity
                animation.calculationMode = .cubic
                animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)
                bar.add(animation, forKey: "level")
            }
        }
    }
}

/// Two small items either side of the camera housing.
struct Wings<Leading: View, Trailing: View>: View {
    let housing: CGSize
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: housing.width) {
            // The clear views keep each side its full width even when it is empty.
            // Without them the other side would slide behind the camera.
            ZStack { Color.clear; leading }
            ZStack { Color.clear; trailing }
        }
        .frame(height: housing.height)
        .frame(maxWidth: .infinity)
    }
}

/// The second of two activities sharing the island.
struct CompanionView: View {
    let activity: Activity

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: activity.symbolName).font(.system(size: 11, weight: .semibold)).foregroundStyle(activity.color)
            ActivityValue(activity: activity).font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        }
        .lineLimit(1)
        .fixedSize()
    }
}

extension AnyTransition {
    /// Words appear once the shape has begun to open, and leave before it closes on them.
    static var content: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.14).delay(0.03)),
            removal: .opacity.animation(.easeIn(duration: 0.07))
        )
    }
}

struct PageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        if count > 1 {
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { i in
                    Circle().fill(.primary.opacity(i == index ? 0.9 : 0.3)).frame(width: 5, height: 5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Activity \(index + 1) of \(count)")
        }
    }
}

extension Activity {
    var color: Color { tint.map { Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue) } ?? .white }
}

extension TransientEvent {
    var color: Color {
        switch tone {
        case .neutral: .white
        case .positive: Color(red: 0.20, green: 0.84, blue: 0.40)
        case .warning: Color(red: 1.0, green: 0.62, blue: 0.10)
        }
    }

    var spokenText: String { [title, value].compactMap(\.self).joined(separator: ", ") }
}
