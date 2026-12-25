import AnimationEngine
import AppKit
import GestureEngine
import IslandCore
import IslandUI
import NotchGeometry
import SwiftUI

/// Runs one island on one display: feeds events to the state machine and draws the result.
///
/// The window is never larger than what it shows. Before an animation it grows once to
/// cover both shapes, and afterwards it shrinks once. It is not resized on every frame,
/// and it never blocks clicks beside a resting island.
public final class IslandController {
    public private(set) var machine: IslandMachine
    public private(set) var layout: IslandLayout
    public let panel: IslandPanel

    private let model: IslandModel
    private let container: IslandContainerView
    private var recognizer = SwipeRecognizer()
    private var timers: [TimerKind: Task<Void, Never>] = [:]
    private var settling: Task<Void, Never>?
    /// Left out of screenshots and recordings. Newer recording tools may ignore this.
    /// Fixed for the life of the window: macOS never hides a window again once it was shown to recorders.
    public let hidesFromCapture: Bool
    /// Replaceable, so checks do not depend on the real pointer.
    private let pointerLocation: () -> CGPoint

    public init(
        housing: Housing,
        rules: IslandRules,
        hidesFromCapture: Bool = false,
        pointerLocation: @escaping () -> CGPoint = { NSEvent.mouseLocation }
    ) {
        self.pointerLocation = pointerLocation
        machine = IslandMachine(rules: rules)
        layout = IslandLayout(housing: housing)
        let shape = layout.shape(for: .idle)
        model = IslandModel(shape: shape, housing: housing)
        let frame = layout.panelFrame(for: shape)
        panel = IslandPanel(contentRect: frame)
        self.hidesFromCapture = hidesFromCapture
        if hidesFromCapture { panel.sharingType = .none }
        container = IslandContainerView(frame: CGRect(origin: .zero, size: frame.size))

        let hosting = NSHostingView(rootView: IslandView(model: model))
        hosting.sizingOptions = []
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container

        container.onPointerChange = { [weak self] in self?.syncPointer() }
        container.onClick = { [weak self] in self?.sendFromPointer(.clicked) }
        container.onMiddleClick = { [weak self] in self?.sendFromPointer(.middleClicked) }
        container.onScroll = { [weak self] sample in self?.scroll(sample) }
    }

    public func show() {
        panel.orderFrontRegardless()
        syncPointer()
    }

    public func close() {
        settling?.cancel()
        timers.values.forEach { $0.cancel() }
        timers = [:]
        panel.close()
    }

    public func update(rules: IslandRules) {
        machine.rules = rules
    }

    public func setHidesInMissionControl(_ hides: Bool) {
        // `.transient` hides in Mission Control, `.stationary` stays put.
        panel.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, hides ? .transient : .stationary,
        ]
    }

    /// Moves to a new place at once, for example after a resolution change.
    public func update(housing: Housing) {
        guard housing != layout.housing else { return }
        layout = IslandLayout(housing: housing)
        model.housing = housing.rect.size
        model.hasCamera = housing.kind == .physicalNotch
        render(animated: false)
        syncPointer()
    }

    public func update(style: IslandStyle) {
        guard style != model.style else { return }
        model.style = style
        render(animated: true)
    }

    public func setMedia(_ media: MediaContent?, for id: ActivityID) {
        guard model.media[id] != media else { return }
        withAnimation(contentAnimation) { model.media[id] = media }
        render(animated: true)
    }

    public func media(for id: ActivityID) -> MediaContent? { model.media[id] }

    public var nudge: CGFloat { model.nudge }

    /// The shape being drawn, or heading for.
    public var shape: IslandShapeSpec { model.shape }

    public func setCalendar(_ calendar: CalendarModel?) {
        guard calendar !== model.calendar else { return }
        model.calendar = calendar
        render(animated: true)
    }

    public func setFocusSymbol(_ symbol: String?) {
        if symbol != model.focusSymbol { model.focusSymbol = symbol }
    }

    public func setOutput(_ output: OutputContent?) {
        if output != model.output { model.output = output }
    }

    public var onSetVolume: ((Double) -> Void)? {
        get { model.onSetVolume }
        set { model.onSetVolume = newValue }
    }

    /// A small stretch that says a level cannot go any further.
    public func bump(up: Bool) {
        guard machine.presentation == .transient, !reducesMotion else { return }
        let rest = layout.shape(for: extent(of: machine))
        var stretched = rest
        stretched.size.width += up ? 14 : -8
        stretched.size.height += up ? 3 : -1
        settling?.cancel()
        settling = nil
        setPanelFrame(panel.frame.union(layout.panelFrame(for: stretched)))
        withAnimation(.spring(response: 0.12, dampingFraction: 0.8)) { model.shape = stretched }
        settling = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let self else { return }
            settling = nil
            render(animated: true)
        }
    }

    public var onCommand: ((MediaCommand) -> Void)? {
        get { model.onCommand }
        set { model.onCommand = newValue }
    }

    public func send(_ event: IslandEvent) {
        let before = machine
        for effect in machine.handle(event) { run(effect) }
        if machine != before { render(animated: true) }
    }

    /// Matches the state to where the pointer really is. Used for enter and exit events too,
    /// because they can arrive late or go missing while the window changes size.
    public func syncPointer() {
        // At the very top of the screen the pointer reads as one point above the window.
        let area = panel.frame.extendedUp(by: 1)
        let inside = area.contains(pointerLocation())
        if inside != machine.isPointerInside { send(inside ? .pointerEntered : .pointerExited) }
    }

    // MARK: - Effects

    private func run(_ effect: IslandEffect) {
        switch effect {
        case .startTimer(let token, let delay):
            timers[token.kind]?.cancel()
            timers[token.kind] = Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                self?.send(.timerFired(token))
            }
        case .cancelTimer(let kind):
            timers.removeValue(forKey: kind)?.cancel()
        case .haptic:
            if model.style.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        case .skip(let forward):
            if let command = skipCommand(forward: forward) { model.onCommand?(command) }
        }
    }

    private func scroll(_ sample: ScrollSample) {
        switch recognizer.handle(sample) {
        case .ignored:
            break
        case .tracking(let direction, let progress):
            pull(direction, progress)
        case .committed(let direction):
            sendFromPointer(.swiped(direction))
            release()
        case .cancelled:
            release()
        }
    }

    /// What a sideways swipe means for the current player, or nil if it cannot skip.
    private func skipCommand(forward: Bool) -> MediaCommand? {
        guard let media = model.selectedMedia else { return nil }
        if media.skipsByInterval { return media.canSeek ? .skip(forward ? 15 : -15) : nil }
        return media.canSkipTracks ? (forward ? .next : .previous) : nil
    }

    private var reducesMotion: Bool {
        model.style.reducesMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// For content that changes while the shape stays, such as a level, a title or the play button.
    private var contentAnimation: Animation? {
        if reducesMotion || (machine.presentation == .transient && model.style.hudSpeed == .instant) { return nil }
        return Motion.quick.animation(reduceMotion: false)
    }

    private func release() {
        if model.nudge != 0 { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { model.nudge = 0 } }
        render(animated: true)
    }

    /// Bends the island towards what the swipe would do, following the fingers.
    private func pull(_ direction: SwipeDirection, _ progress: CGFloat) {
        guard !reducesMotion else { return }
        // Ask a copy of the machine, so the rules live in one place.
        var next = machine
        let effects = next.handle(.swiped(direction))
        if let forward = effects.compactMap({ if case .skip(let forward) = $0 { forward } else { nil } }).first {
            guard skipCommand(forward: forward) != nil else { return }
            let lean = 16 * progress * (direction == .left ? -1 : 1)
            withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.9)) { model.nudge = lean }
            return
        }
        guard next.presentation != machine.presentation || next.selected != machine.selected else { return }

        let rest = layout.shape(for: extent(of: machine))
        var goal = layout.shape(for: extent(of: next))
        if goal == rest { goal.size.height += 30 }

        settling?.cancel()
        settling = nil
        // Grow the window to the furthest point once, not on every event.
        setPanelFrame(panel.frame.union(layout.panelFrame(for: goal)))
        let target = rest.interpolated(to: goal, by: 0.42 * progress)
        withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.9)) { model.shape = target }
    }

    /// The window can grow under a still pointer, and then macOS does not report it entering.
    /// Without this, the island would think nobody is there and close itself.
    private func sendFromPointer(_ event: IslandEvent) {
        syncPointer()
        send(event)
    }

    // MARK: - Drawing

    private func extent(of machine: IslandMachine) -> IslandExtent {
        let selected = machine.selected
        let hasMedia = selected.map { model.media[$0.id] != nil } ?? false
        // Without its data, a player or calendar would be an empty panel.
        let panel: ActivityPanel = switch selected?.panel {
        case _ where hasMedia: .player
        case .calendar where model.calendar != nil: .calendar
        default: .overview
        }
        return IslandDesign.extent(for: machine.presentation, ContentTraits(
            hasMeter: hasMedia || selected?.timeline != nil,
            showsTwo: model.style.showsTwoActivities && machine.companion != nil,
            showsTitle: machine.transient?.showsTitle ?? false,
            hasActivity: selected != nil,
            panel: panel
        ))
    }

    private func render(animated: Bool) {
        let hasNotch = layout.housing.kind == .physicalNotch
        let presentation = machine.presentation
        let target = layout.shape(for: extent(of: machine))

        // Over a real notch there is nothing to hide: the housing itself is black.
        let isInvisible = presentation == .hidden || (presentation == .idle && model.style.hidesWhenIdle)
        let shown: Presentation = switch (isInvisible, hasNotch) {
        case (true, true): .idle
        case (true, false): .hidden
        default: presentation
        }
        panel.ignoresMouseEvents = shown == .hidden
        container.passesClicksToContent = presentation == .expanded

        let apply = { [model, machine] in
            model.shape = target
            model.presentation = shown
            model.activities = machine.activities
            model.selected = machine.selected
            model.companion = model.style.showsTwoActivities ? machine.companion : nil
            model.transient = machine.transient
        }
        let finalFrame = layout.panelFrame(for: target)

        guard animated, target != model.shape || shown != model.presentation else {
            withAnimation(animated ? contentAnimation : nil, apply)
            // Only the content changed. Shrinking now would cut off an animation still running.
            if animated, settling != nil { return }
            settling?.cancel()
            settling = nil
            setPanelFrame(finalFrame)
            return
        }
        settling?.cancel()

        let motion: Motion = switch presentation {
        case _ where model.style.savesEnergy: .quick
        case .expanded: .expand
        case .hidden, .idle: .collapse
        case .transient where model.style.hudSpeed != .smooth: .quick
        default: .adjust
        }
        let reduceMotion = reducesMotion
            || (presentation == .transient && model.style.hudSpeed == .instant)
        // Springs overshoot a little, so leave them room.
        setPanelFrame(panel.frame.union(finalFrame.insetBy(dx: -12, dy: 0).extendedDown(by: 12)))
        withAnimation(motion.animation(reduceMotion: reduceMotion), apply)
        settling = Task { [weak self] in
            try? await Task.sleep(for: motion.settleTime(reduceMotion: reduceMotion))
            guard !Task.isCancelled, let self else { return }
            settling = nil
            setPanelFrame(finalFrame)
            syncPointer()
        }
    }

    private func setPanelFrame(_ frame: CGRect) {
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }
}

private extension CGRect {
    func extendedUp(by amount: CGFloat) -> CGRect {
        CGRect(x: minX, y: minY, width: width, height: height + amount)
    }

    func extendedDown(by amount: CGFloat) -> CGRect {
        CGRect(x: minX, y: minY - amount, width: width, height: height + amount)
    }
}
