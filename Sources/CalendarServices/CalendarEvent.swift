import Foundation

public struct EventColor: Equatable, Sendable {
    public var red, green, blue: Double
    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct CalendarEvent: Equatable, Sendable, Identifiable {
    /// Unique for each occurrence of a repeating event.
    public var id: String { "\(itemID)@\(Int(start.timeIntervalSince1970))" }
    /// What Calendar calls the event.
    public var itemID: String
    public var calendarID: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var color: EventColor
    public var link: URL?
    public var isDeclined: Bool
    public var isSubscribed: Bool

    public init(
        itemID: String, calendarID: String = "", title: String, start: Date, end: Date, isAllDay: Bool = false,
        color: EventColor = EventColor(red: 0.3, green: 0.6, blue: 1), link: URL? = nil,
        isDeclined: Bool = false, isSubscribed: Bool = false
    ) {
        self.itemID = itemID
        self.calendarID = calendarID
        self.title = title
        self.start = start
        self.end = max(end, start)
        self.isAllDay = isAllDay
        self.color = color
        self.link = link
        self.isDeclined = isDeclined
        self.isSubscribed = isSubscribed
    }
}

public struct CalendarSource: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// Finds the link to a video call in an event.
public enum MeetingLink {
    private static let hosts = [
        "zoom.us", "zoomgov.com", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com",
        "whereby.com", "meet.jit.si", "chime.aws", "gotomeeting.com", "goto.com", "around.co", "bluejeans.com", "ringcentral.com",
        "discord.gg", "riverside.fm", "vc.larksuite.com", "meet.proton.me",
    ]

    /// Looks in the event's own link first, then its place, then its notes.
    public static func find(url: URL?, location: String?, notes: String?) -> URL? {
        if let url, isMeeting(url) { return url }
        for text in [location, notes].compactMap(\.self) {
            guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
            let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            if let link = matches.compactMap(\.url).first(where: isMeeting) { return link }
        }
        return nil
    }

    static func isMeeting(_ url: URL) -> Bool {
        guard url.scheme == "https" || url.scheme == "http", let host = url.host()?.lowercased(),
              hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return false }
        // The services' home and help pages are not calls.
        return url.path().count > 1 && !url.path().hasPrefix("/support")
    }
}
