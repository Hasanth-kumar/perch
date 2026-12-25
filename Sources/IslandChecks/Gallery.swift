import AppKit
import IslandCore
import IslandUI
import NotchGeometry
import SwiftUI

/// Draws every state with the app's own views, over a stand-in desktop.
enum Gallery {
    static func save(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let renderer = ImageRenderer(content: GalleryView().environment(\.isStaticRender, true))
        renderer.scale = 2
        let url = folder.appending(path: "states.png")
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? png.write(to: url)) != nil else { return print("FAIL could not draw the gallery") }
        print("Saved", url.path(percentEncoded: false))
    }
}

private struct Example: Identifiable {
    var id: String { caption }
    var caption: String
    var presentation: Presentation
    var music = true
    var meeting = false
    var event: TransientEvent?
    var dark = false
    var pill = false
    var outline = OutlineStyle.automatic
    var output: OutputContent?
    var ongoing = false
    var focus: String?
    var calendar: CalendarModel?
    var isAdjustingVolume = false
    var change: (inout MediaContent) -> Void = { _ in }
    /// How far a downward swipe has pulled the island open.
    var pull: CGFloat = 0

    var isTall: Bool { presentation == .expanded || pull > 0 }

    func model() -> IslandModel {
        let housing = pill
            ? Housing(kind: .pill, rect: CGRect(x: 0, y: 0, width: 120, height: 20))
            : Housing(kind: .physicalNotch, rect: CGRect(x: 0, y: 0, width: 179, height: 32))
        let layout = IslandLayout(housing: housing)
        func shape(_ p: Presentation) -> IslandShapeSpec {
            layout.shape(for: IslandDesign.extent(for: p, ContentTraits(
                hasMeter: music || ongoing, showsTwo: music && meeting, showsTitle: event?.showsTitle ?? false, hasActivity: meeting,
                panel: music ? .player : meeting && calendar != nil ? .calendar : .overview
            )))
        }
        let model = IslandModel(shape: shape(presentation).interpolated(to: shape(.expanded), by: 0.42 * pull), housing: housing)
        model.style.outline = outline
        model.presentation = presentation
        var running = SampleContent.meeting
        if ongoing {
            running.value = "24m"
            running.timeline = Date.now.addingTimeInterval(-2160)...Date.now.addingTimeInterval(1440)
        }
        model.activities = (music ? [SampleContent.music] : []) + (meeting ? [running] : [])
        model.calendar = calendar
        model.selected = model.activities.first
        model.companion = model.activities.count > 1 ? model.activities[1] : nil
        model.transient = event
        model.output = output
        model.focusSymbol = focus
        if music {
            var media = SampleContent.media
            change(&media)
            model.media[SampleContent.music.id] = media
        }
        return model
    }
}

private struct GalleryView: View {
    private static let headphones = OutputContent(name: "AirPods Pro", symbolName: "airpods.pro", level: 0.45, canSetLevel: true)

    private let rows: [[Example]] = [
        [
            Example(caption: "Music", presentation: .compact),
            Example(caption: "Music and a meeting", presentation: .compact, meeting: true),
            Example(caption: "A meeting on its own", presentation: .compact, music: false, meeting: true),
        ],
        [
            Example(caption: "New song", presentation: .peek),
            Example(caption: "Volume", presentation: .transient, event: SampleContent.volume(0.64)),
            Example(caption: "Low battery", presentation: .transient, event: SampleContent.lowBattery),
        ],
        [
            Example(caption: "Headphones connected", presentation: .transient, event: TransientEvent(
                key: "device", rank: .notification, title: "AirPods Pro", symbolName: "airpods.pro", value: "82%", level: 0.82, showsTitle: true
            )),
            Example(caption: "Focus turned on", presentation: .transient, event: TransientEvent(
                key: "focus", rank: .notification, title: "Do Not Disturb", symbolName: "moon.fill", value: "On", showsTitle: true
            )),
            Example(caption: "Brightness, dark mode", presentation: .transient, event: TransientEvent(
                key: "brightness", rank: .hud, title: "Brightness", symbolName: "sun.max.fill", value: "75%", level: 0.75
            ), dark: true),
        ],
        [
            Example(caption: "Player with its sound output", presentation: .expanded, output: Self.headphones),
            Example(caption: "Setting the volume in the player", presentation: .expanded, output: Self.headphones, isAdjustingVolume: true),
            Example(caption: "Output without a volume", presentation: .expanded, output: OutputContent(
                name: "LG HDR 4K", symbolName: "display", level: 0, canSetLevel: false
            ), isAdjustingVolume: true),
        ],
        [
            Example(caption: "Opened", presentation: .expanded, meeting: true),
            Example(caption: "Volume changed while open", presentation: .expanded, event: SampleContent.volume(0.64)),
            Example(caption: "Opened with nothing going on", presentation: .expanded, music: false),
        ],
        [
            Example(caption: "A meeting in progress", presentation: .compact, music: false, meeting: true, ongoing: true),
            Example(caption: "Its title, when it starts", presentation: .peek, music: false, meeting: true, ongoing: true),
            Example(caption: "Focus in place of the sound bars", presentation: .compact, focus: "book.fill"),
        ],
        [
            Example(caption: "Calendar", presentation: .expanded, music: false, meeting: true, calendar: SampleContent.calendar()),
            Example(caption: "A busy day", presentation: .expanded, music: false, meeting: true, calendar: SampleContent.calendar(busy: true)),
            Example(caption: "A free day, with the lunar date", presentation: .expanded, music: false, meeting: true, calendar: SampleContent.calendar(free: true)),
        ],
        [
            Example(caption: "Shuffle, repeat one and an explicit song", presentation: .expanded, change: {
                $0.isShuffled = true; $0.repeatMode = .one; $0.isExplicit = true
            }),
            Example(caption: "Podcast with a long title", presentation: .expanded, change: {
                $0.skipsByInterval = true; $0.title = "How the last lighthouse keepers left the northern coast"
                $0.artist = "Slow Water"; $0.duration = 4210; $0.position.elapsed = 1312; $0.isPlaying = false
            }),
            Example(caption: "Live radio without artwork", presentation: .expanded, change: {
                $0.isLive = true; $0.duration = nil; $0.artwork = nil; $0.tint = .white; $0.title = "Morning Show"
                $0.artist = "Harbour FM"; $0.canSkipTracks = false
            }),
        ],
        [
            Example(caption: "Being pulled open", presentation: .compact, pull: 0.8),
            Example(caption: "Dark mode, thin outline", presentation: .expanded, dark: true),
            Example(caption: "Dark mode, outline in the song's colour", presentation: .expanded, dark: true, outline: .tinted),
        ],
        [
            Example(caption: "Pill at rest, for displays without a notch", presentation: .idle, music: false, pill: true),
            Example(caption: "Pill with music", presentation: .compact, pill: true),
            Example(caption: "Pill with volume, dark mode", presentation: .transient, event: SampleContent.volume(0.3), dark: true, pill: true),
        ],
        [
            Example(caption: "Pill opened", presentation: .expanded, meeting: true, pill: true),
            Example(caption: "Pill opened with no music", presentation: .expanded, music: false, meeting: true, pill: true),
            Example(caption: "Pill opened, dark mode", presentation: .expanded, dark: true, pill: true),
        ],
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 20) {
                    ForEach(rows[i]) { example in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(example.caption).font(.system(size: 13, weight: .semibold))
                            Scene(example: example)
                        }
                    }
                }
            }
        }
        .padding(30)
        .background(Color(red: 0.93, green: 0.94, blue: 0.95))
        .environment(\.colorScheme, .light)
    }
}

/// The top middle of a screen, at actual size.
private struct Scene: View {
    let example: Example

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: example.dark
                    ? [Color(red: 0.05, green: 0.06, blue: 0.10), Color(red: 0.10, green: 0.14, blue: 0.22)]
                    : [Color(red: 0.55, green: 0.70, blue: 0.84), Color(red: 0.82, green: 0.89, blue: 0.93)],
                startPoint: .top, endPoint: .bottom
            )
            IslandView(model: example.model(), isAdjustingVolume: example.isAdjustingVolume)
                .padding(.top, example.pill ? 2 : 0)
                .environment(\.colorScheme, example.dark ? .dark : .light)
        }
        .frame(width: 480, height: example.calendar != nil ? 204 : example.isTall ? 172 : 66)
        .clipShape(.rect(cornerRadius: 8, style: .continuous))
    }
}
