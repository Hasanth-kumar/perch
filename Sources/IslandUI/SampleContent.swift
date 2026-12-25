import ArtworkColor
import IslandCore
import SwiftUI

/// Made-up content for judging the design before real services exist.
public enum SampleContent {
    public static let music = Activity(
        id: ActivityID("sample.music"), priority: .media, title: "Night Ferry", symbolName: "music.note", panel: .player
    )
    public static let meeting = Activity(
        id: ActivityID("sample.meeting"), priority: .calendar, title: "Design review in 12 minutes", symbolName: "calendar", value: "12m",
        panel: .calendar, tint: ActivityTint(red: 0.45, green: 0.75, blue: 1)
    )

    public static let media = MediaContent(
        title: "Night Ferry", artist: "Harbour Lights Trio", artwork: artwork, artworkKey: "sample",
        tint: picture.map { Color(ArtworkTint.tint(for: $0)) } ?? .white,
        // Rate 0, so pictures of it are always the same.
        position: PlaybackPosition(elapsed: 97, date: .distantPast, rate: 0), duration: 252, isPlaying: true
    )

    /// A made-up month around a fixed day, so pictures of it stay the same.
    public static func calendar(busy: Bool = false, free: Bool = false) -> CalendarModel {
        let model = CalendarModel()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        model.calendar = calendar
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 9, minute: 48))!
        model.today = today
        model.showsLunar = free
        model.gridDays = { month in
            guard let start = calendar.dateInterval(of: .month, for: month)?.start,
                  let first = calendar.dateInterval(of: .weekOfMonth, for: start)?.start else { return [] }
            return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
        }
        func item(_ title: String, _ day: Int, _ hour: Int, _ minutes: Int, _ color: Color, link: Bool = false, allDay: Bool = false) -> CalendarItem {
            let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
            return CalendarItem(
                id: "\(title)\(day)", title: title, start: start, end: start + Double(minutes) * 60,
                isAllDay: allDay, color: color, hasLink: link
            )
        }
        let blue = Color(red: 0.35, green: 0.68, blue: 1), green = Color(red: 0.35, green: 0.82, blue: 0.5), red = Color(red: 1, green: 0.42, blue: 0.42)
        for day in [3, 8, 10, 15, 21, 29] { model.days[calendar.date(from: DateComponents(year: 2026, month: 12, day: day))!] = [item("Class", day, 9, 60, green)] }
        for day in [4, 18, 24, 25] { model.days[calendar.date(from: DateComponents(year: 2026, month: 12, day: day))!] = [item("Day off", day, 0, 1440, red, allDay: true)] }
        guard !free else { return model }
        var items = [item("Design review", 16, 10, 45, blue, link: true), item("Lunch with Mira", 16, 13, 60, green), item("Pick up the parcel", 16, 17, 30, red)]
        if busy { items += [item("Call the bank", 16, 18, 15, blue), item("Swimming", 16, 19, 60, green), item("Film night", 16, 20, 150, red)] }
        model.days[calendar.startOfDay(for: today)] = items
        return model
    }

    public static func volume(_ level: Double) -> TransientEvent {
        let symbol = switch level {
        case ...0: "speaker.slash.fill"
        case ..<0.34: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
        return TransientEvent(
            key: "volume", rank: .hud, title: "Volume", symbolName: symbol,
            value: level.formatted(.percent.precision(.fractionLength(0))), level: level
        )
    }

    public static let charging = TransientEvent(
        key: "power", rank: .notification, title: "Charging", symbolName: "bolt.fill",
        value: "82%", level: 0.82, tone: .positive, duration: .seconds(3)
    )
    public static let lowBattery = TransientEvent(
        key: "power", rank: .notification, title: "Low battery", symbolName: "battery.25percent",
        value: "10%", level: 0.1, tone: .warning, duration: .seconds(3)
    )

    public static let artwork = picture.map { Image(decorative: $0, scale: 2) }

    private static let picture: CGImage? = {
        let renderer = ImageRenderer(content: FerryPicture())
        renderer.scale = 2
        return renderer.cgImage
    }()
}

/// An original picture drawn in code: a ferry crossing at dusk.
private struct FerryPicture: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func fill(_ rect: CGRect, _ color: Color) { context.fill(Path(rect), with: .color(color)) }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.14, green: 0.20, blue: 0.45), Color(red: 0.55, green: 0.32, blue: 0.58),
                    Color(red: 0.98, green: 0.60, blue: 0.58),
                ]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.62)
            ))
            context.fill(
                Path(ellipseIn: CGRect(x: w * 0.56, y: h * 0.34, width: w * 0.26, height: w * 0.26)),
                with: .color(Color(red: 1, green: 0.86, blue: 0.62))
            )
            fill(CGRect(x: 0, y: h * 0.58, width: w, height: h * 0.42), Color(red: 0.05, green: 0.23, blue: 0.34))
            for (i, width) in [0.30, 0.22, 0.34, 0.16, 0.26].enumerated() {
                let y = h * (0.62 + Double(i) * 0.065)
                fill(CGRect(x: w * (0.69 - width / 2), y: y, width: w * width, height: h * 0.014),
                     Color(red: 1, green: 0.72, blue: 0.62).opacity(0.85 - Double(i) * 0.13))
            }
            var hull = Path()
            hull.move(to: CGPoint(x: w * 0.14, y: h * 0.53))
            hull.addLine(to: CGPoint(x: w * 0.52, y: h * 0.53))
            hull.addLine(to: CGPoint(x: w * 0.47, y: h * 0.60))
            hull.addLine(to: CGPoint(x: w * 0.18, y: h * 0.60))
            hull.closeSubpath()
            let dark = Color(red: 0.06, green: 0.10, blue: 0.22)
            context.fill(hull, with: .color(dark))
            fill(CGRect(x: w * 0.21, y: h * 0.47, width: w * 0.24, height: h * 0.06), dark)
            fill(CGRect(x: w * 0.27, y: h * 0.41, width: w * 0.05, height: h * 0.06), dark)
            for i in 0..<5 {
                fill(CGRect(x: w * (0.23 + Double(i) * 0.043), y: h * 0.49, width: w * 0.022, height: h * 0.018),
                     Color(red: 1, green: 0.86, blue: 0.55))
            }
        }
        .frame(width: 340, height: 340)
    }
}
