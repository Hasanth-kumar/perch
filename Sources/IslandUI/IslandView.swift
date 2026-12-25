import IslandCore
import NotchGeometry
import SwiftUI

/// The island. Black throughout, and its lower contour is the only meter: it shows playback,
/// volume and charge, runs under the camera where it stays visible, and is also the scrubber.
public struct IslandView: View {
    let model: IslandModel

    @ViewState private var isHoveringLine = false
    @ViewState private var isHoveringArtwork = false
    @ViewState private var scrub: Double?
    /// While true, the line in the player shows and sets the volume instead of the position.
    @ViewState private var isAdjustingVolume: Bool
    @ViewState private var volumeTouches = 0
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.colorSchemeContrast) private var contrast

    public init(model: IslandModel, isAdjustingVolume: Bool = false) {
        self.model = model
        _isAdjustingVolume = ViewState(initialValue: isAdjustingVolume)
    }

    public var body: some View {
        IslandShape(spec: model.shape)
            .fill(.black)
            .overlay { outline }
            .overlay { meter }
            .overlay(alignment: .top) {
                ZStack(alignment: .topLeading) {
                    content
                    artwork
                }
                .offset(x: model.nudge)
                .frame(width: model.shape.size.width, height: model.shape.size.height, alignment: .top)
                .clipShape(IslandShape(spec: model.shape))
            }
            .overlay(alignment: .top) { scrubber }
            .environment(\.colorScheme, .dark)
            .onChange(of: model.presentation) { isAdjustingVolume = false }
            .opacity(model.presentation == .hidden ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
    }

    // MARK: - Outline

    private var outlineColor: Color? {
        // Around a resting notch it would only trace the hardware.
        if model.presentation == .hidden || (model.presentation == .idle && model.hasCamera) { return nil }
        if contrast == .increased { return .white.opacity(0.75) }
        switch model.style.outline {
        case .never: return nil
        case .always: return .white.opacity(0.24)
        case .automatic: return systemScheme == .dark ? .white.opacity(0.24) : nil
        case .tinted: return (model.selectedMedia?.tint ?? .white).opacity(0.6)
        }
    }

    @ViewBuilder private var outline: some View {
        if let color = outlineColor {
            let shape = IslandShape(spec: model.shape)
            // Half of the stroke is clipped away, which leaves one point inside the edge.
            shape.stroke(color, lineWidth: 2)
                .clipShape(shape)
                // A notch continues off the top of the screen, so it has no line there.
                .mask { Rectangle().padding(.top, model.shape.topRadius > 0 ? 0 : 1.5) }
                .transition(.opacity)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Meter

    @ViewBuilder private var meter: some View {
        Group {
            if model.presentation == .transient {
                if let event = model.transient, let level = event.level { line(level, event.color, width: 3) }
            } else if model.presentation == .compact || model.presentation == .peek, model.selectedMedia == nil,
                      let activity = model.selected, let timeline = activity.timeline {
                let length = timeline.upperBound.timeIntervalSince(timeline.lowerBound)
                let position = PlaybackPosition(elapsed: 0, date: timeline.lowerBound, rate: 1)
                TimelineView(PlaybackSchedule(position: position, step: max(length / Double(model.shape.size.width), 1))) { context in
                    line(min(max(context.date.timeIntervalSince(timeline.lowerBound) / max(length, 1), 0), 1), activity.color, width: 2)
                }
            } else if model.presentation != .hidden, model.presentation != .idle, let media = model.selectedMedia {
                let isOpen = model.presentation == .expanded
                let width: CGFloat = !isOpen ? 2 : isHoveringLine || scrub != nil ? 5 : 3
                if isAdjustingVolume, let output = model.output {
                    line(output.canSetLevel ? output.level : 0, .white, width: width)
                } else {
                // While small, a redraw is only worth it once the line has moved by about a point.
                // Open, it moves by a quarter of one, which looks continuous.
                let perPoint = (media.duration ?? 0) / Double(model.shape.size.width)
                let step = isOpen ? min(perPoint / 4, 1) : max(perPoint, 1)
                TimelineView(PlaybackSchedule(position: media.position, step: step)) { context in
                    line(scrub ?? media.progress(at: context.date) ?? 0, media.tint, width: width)
                }
                }
            }
        }
        .transition(.opacity)
        .accessibilityHidden(true)
    }

    private func line(_ level: Double, _ color: Color, width: CGFloat) -> some View {
        let line = LowerEdge(spec: model.shape, inset: IslandDesign.meterInset(model.presentation))
        let style = StrokeStyle(lineWidth: width, lineCap: .round)
        return ZStack {
            line.stroke(.white.opacity(contrast == .increased ? 0.4 : 0.2), style: style)
            if level > 0 { line.trim(from: 0, to: level).stroke(color, style: style) }
        }
    }

    private func fraction(at x: CGFloat) -> Double {
        Double(IslandOutline.lowerEdgeFraction(at: x, model.shape, inset: IslandDesign.meterInset(.expanded)))
    }

    /// The strip along the line that can be dragged.
    private func handle(_ changed: @escaping (Double) -> Void, ended: @escaping () -> Void) -> some View {
        Color.clear
            .frame(width: model.shape.size.width, height: 16)
            .contentShape(.rect)
            .onHover { hovering in withAnimation(.smooth(duration: 0.15)) { isHoveringLine = hovering } }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { changed(fraction(at: $0.location.x)) }
                    .onEnded { _ in ended() }
            )
            .offset(y: model.shape.size.height - 16)
            .accessibilityElement()
    }

    @ViewBuilder private var scrubber: some View {
        if model.presentation == .expanded, isAdjustingVolume, let output = model.output, output.canSetLevel, model.selectedMedia != nil {
            handle { level in
                volumeTouches += 1
                model.onSetVolume?(level)
            } ended: {}
                .accessibilityLabel("Volume")
                .accessibilityValue(output.level.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityAdjustableAction { direction in
                    model.onSetVolume?(min(max(output.level + (direction == .increment ? 0.0625 : -0.0625), 0), 1))
                }
        } else if model.presentation == .expanded, let media = model.selectedMedia, media.canSeek, let duration = media.duration {
            handle { scrub = $0 } ended: {
                if let scrub { model.onCommand?(.seek(scrub)) }
                scrub = nil
            }
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(MediaContent.clock(media.elapsed(at: .now))) of \(MediaContent.clock(duration))")
                .accessibilityAdjustableAction { direction in
                    model.onCommand?(.skip(direction == .increment ? 10 : -10))
                }
        }
    }

    // MARK: - Content

    @ViewBuilder private var artwork: some View {
        if let media = model.selectedMedia {
            let place = IslandDesign.artwork(for: model.presentation, housing: model.housing)
            let shown = place ?? IslandDesign.ArtworkPlacement(size: 12, radius: 3, origin: CGPoint(x: 14, y: 10))
            ArtworkView(media: media, size: shown.size, radius: shown.radius)
                .overlay {
                    RoundedRectangle(cornerRadius: shown.radius, style: .continuous)
                        .fill(.white.opacity(isHoveringArtwork && model.presentation == .expanded ? IslandDesign.highlight : 0))
                        .allowsHitTesting(false)
                }
                .onHover { hovering in withAnimation(.easeOut(duration: 0.12)) { isHoveringArtwork = hovering } }
                .offset(x: shown.origin.x, y: shown.origin.y)
                .opacity(place == nil ? 0 : 1)
                .onTapGesture { model.onCommand?(.openSource) }
                .allowsHitTesting(model.presentation == .expanded)
                .accessibilityElement()
                .accessibilityLabel("Open player")
                .accessibilityAddTraits(.isButton)
                .accessibilityHidden(model.presentation != .expanded)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private var content: some View {
        switch model.presentation {
        case .hidden, .idle:
            EmptyView()
        case .compact:
            compact.transition(.content)
        case .peek:
            peek.transition(.content)
        case .transient:
            if let event = model.transient { message(event).transition(.content) }
        case .expanded:
            Group {
                if let media = model.selectedMedia {
                    player(media)
                } else if model.selected?.panel == .calendar, let calendar = model.calendar {
                    // At its final size from the start. Following the island's size would lay out the
                    // whole month again for every frame of the opening.
                    let size = CGSize(width: model.housing.width + IslandDesign.calendarWing * 2, height: IslandDesign.band(model.housing))
                    Color.clear.overlay(alignment: .top) {
                        CalendarPanel(model: calendar, band: size.height).frame(width: size.width).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    overview
                }
            }
            .overlay(alignment: .topTrailing) { badge }
            .transition(.content)
        }
    }

    @ViewBuilder private var compact: some View {
        if let activity = model.selected {
            Wings(housing: model.housing) {
                if model.selectedMedia == nil {
                    Image(systemName: activity.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(activity.color)
                }
            } trailing: {
                if let companion = model.companion {
                    CompanionView(activity: companion)
                } else if let media = model.selectedMedia {
                    if let focus = model.focusSymbol {
                        Image(systemName: focus).font(.system(size: 12, weight: .semibold)).foregroundStyle(media.tint)
                    } else {
                        WaveformView(isPlaying: media.isPlaying, color: media.tint, isStill: model.style.savesEnergy || model.style.reducesMotion)
                    }
                } else {
                    ActivityValue(activity: activity).font(.system(size: 12, weight: .semibold).monospacedDigit()).lineLimit(1).fixedSize()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(compactLabel(activity))
        }
    }

    private func compactLabel(_ activity: Activity) -> String {
        let first = model.selectedMedia?.spokenName ?? activity.title
        return [first, model.companion?.title].compactMap(\.self).joined(separator: ". ")
    }

    @ViewBuilder private var peek: some View {
        if let activity = model.selected {
            let media = model.selectedMedia
            Wings(housing: model.housing) {
                HStack(spacing: 6) {
                    if media == nil {
                        Image(systemName: activity.symbolName).font(.system(size: 12, weight: .semibold)).foregroundStyle(activity.color)
                    }
                    Text(media?.title ?? activity.title).font(.system(size: 12, weight: .semibold)).contentTransition(.opacity)
                }
                .padding(.leading, media == nil ? 12 : 37)
                .frame(maxWidth: .infinity, alignment: .leading)
            } trailing: {
                Group {
                    if let media { Text(media.artist).contentTransition(.opacity) } else { ActivityValue(activity: activity) }
                }
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.quiet)
                    .minimumScaleFactor(0.85)
                    .padding(.trailing, 14)
                    .padding(.leading, 6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .lineLimit(1)
        }
    }

    private func message(_ event: TransientEvent) -> some View {
        Wings(housing: model.housing) {
            HStack(spacing: 6) {
                Image(systemName: event.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(event.color)
                    .contentTransition(.symbolEffect(.replace))
                if event.showsTitle {
                    Text(event.title).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                }
            }
            .padding(.leading, event.showsTitle ? 12 : 0)
        } trailing: {
            HStack(spacing: 0) {
                if event.showsTitle { Spacer(minLength: 0) }
                Text(event.value ?? event.title)
                    .font(.system(size: event.showsTitle ? 12 : 13, weight: .semibold).monospacedDigit())
                    .contentTransition(.numericText(value: event.level ?? 0))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.trailing, event.showsTitle ? 14 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.spokenText)
    }

    /// The space beside the camera while the island is open: a volume change or other event,
    /// otherwise the position among several activities.
    @ViewBuilder private var badge: some View {
        Group {
            if let event = model.transient {
                HStack(spacing: 5) {
                    Image(systemName: event.symbolName).foregroundStyle(event.color)
                    Text(event.value ?? event.title).contentTransition(.numericText(value: event.level ?? 0))
                }
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(event.spokenText)
            } else if let selected = model.selected {
                HStack(spacing: 8) {
                    PageDots(count: model.activities.count, index: model.activities.firstIndex(of: selected) ?? 0)
                    if let output = model.output, model.selectedMedia != nil { outputButton(output) }
                }
            }
        }
        .padding(.trailing, 22)
        .frame(height: IslandDesign.band(model.housing))
        .transition(.opacity)
    }

    private func outputButton(_ output: OutputContent) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.2)) { isAdjustingVolume.toggle() }
            volumeTouches += 1
        } label: {
            Image(systemName: output.symbolName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isAdjustingVolume ? Color.white : Color.white.opacity(0.65))
                .frame(width: 26, height: 26)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .padding(.trailing, -6)
        .accessibilityLabel("Volume, \(output.name)")
        // Returns to the song's position a while after the last touch.
        .task(id: volumeTouches) {
            guard isAdjustingVolume else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { withAnimation(.smooth(duration: 0.2)) { isAdjustingVolume = false } }
        }
    }

    private func player(_ media: MediaContent) -> some View {
        // The artwork rises into the space beside the camera, so the island can stay shallow.
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                // One title fades into the next in the same place, not beside it.
                ZStack(alignment: .leading) {
                    MarqueeText(media.title, size: 16, weight: .semibold).id(media.title).transition(.opacity)
                }
                if media.isExplicit {
                    Image(systemName: "e.square.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.quiet)
                        .accessibilityLabel("Explicit")
                }
            }
            Text(media.artist).font(.system(size: 13)).foregroundStyle(.quiet).contentTransition(.opacity)
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(.leading, 106)
        .padding(.trailing, 22)
        .padding(.top, model.housing.height + 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            ZStack {
                TransportControls(media: media, send: model.onCommand).foregroundStyle(.white)
                if isAdjustingVolume, let output = model.output {
                    HStack {
                        Text(output.name).lineLimit(1).frame(maxWidth: 96, alignment: .leading)
                        Spacer()
                        if output.canSetLevel { Text(output.level, format: .percent.precision(.fractionLength(0))) }
                    }
                    .allowsHitTesting(false)
                } else {
                TimelineView(PlaybackSchedule(position: media.position, step: 1)) { context in
                    HStack {
                        if let duration = media.duration {
                            let elapsed = scrub.map { $0 * duration } ?? media.elapsed(at: context.date)
                            Text(MediaContent.clock(elapsed))
                            Spacer()
                            Text("−" + MediaContent.clock(duration - elapsed.rounded(.down)))
                        } else if media.isLive {
                            Text("Live")
                            Spacer()
                        }
                    }
                }
                .allowsHitTesting(false)
                }
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.quiet)
            .padding(.horizontal, 22)
            .padding(.bottom, 16)
        }
    }

    /// Time, date and the current activity, for when nothing is playing.
    private var overview: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Redraws once a minute, and only while expanded.
            TimelineView(.everyMinute) { context in
                HStack(alignment: .firstTextBaseline) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 28, weight: .semibold).monospacedDigit())
                    Spacer()
                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .foregroundStyle(.quiet)
                }
            }
            if let activity = model.selected {
                Label(activity.title, systemImage: activity.symbolName)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 24)
        .padding(.top, model.housing.height + 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
