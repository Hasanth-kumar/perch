import GestureEngine

public enum Presentation: Equatable, Sendable {
    case hidden, idle, compact, peek, transient, expanded
}

public enum IslandEvent: Equatable, Sendable {
    case activityStarted(Activity)
    case activityUpdated(Activity)
    case activityEnded(ActivityID)
    case restoreDismissed
    case peek(ActivityID)
    case transient(TransientEvent)
    case pointerEntered
    case pointerExited
    case clicked
    case middleClicked
    case swiped(SwipeDirection)
    case setHidden(Bool)
    case setLocked(Bool)
    case timerFired(TimerToken)
}

public enum TimerKind: Hashable, Sendable, CaseIterable {
    case hoverExpand, hoverCollapse, peek, transient
}

/// The generation lets the machine ignore a timer that fires after being replaced.
public struct TimerToken: Hashable, Sendable {
    public let kind: TimerKind
    public let generation: Int
}

public enum IslandEffect: Equatable, Sendable {
    case startTimer(TimerToken, after: Duration)
    case cancelTimer(TimerKind)
    case haptic
    /// Ask the player for another track.
    case skip(forward: Bool)
}

public struct IslandRules: Equatable, Sendable {
    public var hoverExpands = true
    public var hoverDelay = Duration.milliseconds(120)
    /// False keeps the island shut while nothing is going on.
    public var expandsWhenIdle = true
    /// Long enough to forgive a pointer that slips off the edge.
    public var collapseDelay = Duration.milliseconds(150)
    public var peekDuration = Duration.milliseconds(2500)
    /// True on a physical notch, which stays usable over full-screen apps.
    public var canExpandWhileHidden = true
    public var swipesSkipTracks = true
    /// Swiping left brings the next track in from the right, like turning a page.
    public var skipsNaturally = true

    public init() {}
}

/// Decides what the island shows. It performs no work itself: callers run the returned effects.
///
/// Hidden and locked are flags, not phases, so leaving full screen or unlocking
/// always returns to whatever was going on before.
public struct IslandMachine: Equatable, Sendable {
    public var rules: IslandRules

    /// Highest priority first, then oldest first.
    public private(set) var activities: [Activity] = []
    /// Most recently dismissed last.
    public private(set) var dismissed: [Activity] = []
    public private(set) var transient: TransientEvent?
    public private(set) var isExpanded = false
    public private(set) var isHidden = false
    public private(set) var isLocked = false
    public private(set) var isPointerInside = false

    private var userSelection: ActivityID?
    private var peeking: ActivityID?
    private var queue: [TransientEvent] = []
    private var timers: [TimerKind: Int] = [:]
    private var generation = 0

    private static let queueLimit = 4

    public init(rules: IslandRules = IslandRules()) {
        self.rules = rules
    }

    /// The activity the user sees. Ambient ones only count while the island is open.
    public var selected: Activity? {
        let choices = isExpanded || foreground.isEmpty ? activities : foreground
        return choices.first { $0.id == userSelection } ?? choices.first
    }

    private var foreground: [Activity] {
        activities.filter { $0.priority > .ambient }
    }

    /// The activity shown beside the selected one when there is room for two.
    public var companion: Activity? {
        foreground.first { $0.id != selected?.id }
    }

    public var presentation: Presentation {
        if isExpanded { return .expanded }
        if isHidden { return .hidden }
        if transient != nil { return .transient }
        if peeking != nil { return .peek }
        return foreground.isEmpty ? .idle : .compact
    }

    public var activeTimers: Set<TimerToken> {
        Set(timers.map { TimerToken(kind: $0.key, generation: $0.value) })
    }

    public mutating func handle(_ event: IslandEvent) -> [IslandEffect] {
        var effects: [IslandEffect] = []
        switch event {
        case .activityStarted(let activity):
            dismissed.removeAll { $0.id == activity.id }
            insert(activity)

        case .activityUpdated(let activity):
            if activities.contains(where: { $0.id == activity.id }) {
                insert(activity)
            } else if let index = dismissed.firstIndex(where: { $0.id == activity.id }) {
                dismissed[index] = activity
            }

        case .activityEnded(let id):
            dismissed.removeAll { $0.id == id }
            remove(id, &effects)

        case .restoreDismissed:
            if let activity = dismissed.popLast() {
                insert(activity)
                userSelection = activity.id
            }

        case .peek(let id):
            guard !isExpanded, !isHidden, !isLocked, foreground.contains(where: { $0.id == id }) else { break }
            peeking = id
            start(.peek, after: rules.peekDuration, &effects)

        case .transient(let new):
            present(new, &effects)

        case .pointerEntered:
            guard !isPointerInside else { break }
            isPointerInside = true
            cancel(.hoverCollapse, &effects)
            if rules.hoverExpands, !isExpanded, !isHidden, canExpand {
                start(.hoverExpand, after: rules.hoverDelay, &effects)
            }

        case .pointerExited:
            guard isPointerInside else { break }
            isPointerInside = false
            cancel(.hoverExpand, &effects)
            if isExpanded { start(.hoverCollapse, after: rules.collapseDelay, &effects) }

        case .clicked:
            expand(&effects)

        case .middleClicked:
            cycle(&effects)

        case .swiped(let direction):
            swipe(direction, &effects)

        case .setHidden(let hidden):
            guard hidden != isHidden else { break }
            isHidden = hidden
            if hidden { settle(&effects) }

        case .setLocked(let locked):
            guard locked != isLocked else { break }
            isLocked = locked
            if locked { settle(&effects) }

        case .timerFired(let token):
            fire(token, &effects)
        }
        return effects
    }

    // MARK: - Activities

    private mutating func insert(_ activity: Activity) {
        if let index = activities.firstIndex(where: { $0.id == activity.id }) {
            let old = activities[index].priority
            activities[index] = activity
            if old == activity.priority { return }
            activities.remove(at: index)
        }
        let index = activities.firstIndex { $0.priority < activity.priority } ?? activities.endIndex
        activities.insert(activity, at: index)
    }

    private mutating func remove(_ id: ActivityID, _ effects: inout [IslandEffect]) {
        activities.removeAll { $0.id == id }
        if userSelection == id { userSelection = nil }
        if peeking == id { endPeek(&effects) }
    }

    private mutating func cycle(_ effects: inout [IslandEffect]) {
        let choices = isExpanded ? activities : foreground
        guard choices.count > 1, let current = selected,
              let index = choices.firstIndex(where: { $0.id == current.id }) else { return }
        userSelection = choices[(index + 1) % choices.count].id
        endPeek(&effects)
        effects.append(.haptic)
    }

    private mutating func endPeek(_ effects: inout [IslandEffect]) {
        peeking = nil
        cancel(.peek, &effects)
    }

    // MARK: - Transient events

    private mutating func present(_ new: TransientEvent, _ effects: inout [IslandEffect]) {
        if let current = transient, current.key != new.key {
            if current.rank > new.rank || (current.rank == new.rank && new.rank == .notification) {
                queue.removeAll { $0.key == new.key }
                queue.append(new)
                if queue.count > Self.queueLimit { queue.removeFirst() }
                return
            }
            // A HUD interrupts a notification, which returns afterwards.
            if current.rank < new.rank {
                queue.removeAll { $0.key == current.key }
                queue.insert(current, at: 0)
            }
        }
        queue.removeAll { $0.key == new.key }
        transient = new
        start(.transient, after: new.duration, &effects)
    }

    private mutating func nextTransient(_ effects: inout [IslandEffect]) {
        cancel(.transient, &effects)
        transient = nil
        guard !queue.isEmpty else { return }
        present(queue.removeFirst(), &effects)
    }

    // MARK: - Expanding

    private var canExpand: Bool {
        !isLocked && (!isHidden || rules.canExpandWhileHidden) && (rules.expandsWhenIdle || !foreground.isEmpty)
    }

    private mutating func expand(_ effects: inout [IslandEffect]) {
        guard !isExpanded, canExpand else { return }
        isExpanded = true
        cancel(.hoverExpand, &effects)
        endPeek(&effects)
        effects.append(.haptic)
        // Nothing would ever report the pointer leaving, so leave a timer to close it.
        if !isPointerInside { start(.hoverCollapse, after: rules.collapseDelay, &effects) }
    }

    private mutating func collapse(_ effects: inout [IslandEffect]) {
        // Opening the island again starts with what is going on, not with the calendar.
        if selected?.priority == .ambient { userSelection = nil }
        isExpanded = false
        cancel(.hoverCollapse, &effects)
    }

    /// Returns to rest at once, keeping activities.
    private mutating func settle(_ effects: inout [IslandEffect]) {
        collapse(&effects)
        cancel(.hoverExpand, &effects)
        endPeek(&effects)
    }

    private mutating func swipe(_ direction: SwipeDirection, _ effects: inout [IslandEffect]) {
        switch direction {
        case .down where isExpanded:
            cycle(&effects)
        case .down:
            expand(&effects)
        case .up where isExpanded:
            collapse(&effects)
            effects.append(.haptic)
        case .up where presentation == .transient:
            nextTransient(&effects)
            effects.append(.haptic)
        case .up where presentation == .peek:
            endPeek(&effects)
            effects.append(.haptic)
        case .left, .right:
            guard rules.swipesSkipTracks, selected?.priority == .media, !isLocked,
                  presentation == .compact || presentation == .peek || presentation == .expanded else { return }
            effects += [.haptic, .skip(forward: (direction == .left) == rules.skipsNaturally)]
        case .up where presentation == .compact:
            guard let activity = selected else { return }
            remove(activity.id, &effects)
            dismissed.append(activity)
            cancel(.hoverExpand, &effects)
            effects.append(.haptic)
        case .up:
            break
        }
    }

    // MARK: - Timers

    private mutating func start(_ kind: TimerKind, after delay: Duration, _ effects: inout [IslandEffect]) {
        generation += 1
        timers[kind] = generation
        effects.append(.startTimer(TimerToken(kind: kind, generation: generation), after: delay))
    }

    private mutating func cancel(_ kind: TimerKind, _ effects: inout [IslandEffect]) {
        guard timers.removeValue(forKey: kind) != nil else { return }
        effects.append(.cancelTimer(kind))
    }

    private mutating func fire(_ token: TimerToken, _ effects: inout [IslandEffect]) {
        guard timers[token.kind] == token.generation else { return }
        timers[token.kind] = nil
        switch token.kind {
        case .hoverExpand: if isPointerInside { expand(&effects) }
        case .hoverCollapse: if !isPointerInside { collapse(&effects) }
        case .peek: peeking = nil
        case .transient: nextTransient(&effects)
        }
    }
}
