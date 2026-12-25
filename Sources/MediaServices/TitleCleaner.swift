import Foundation

/// Shortens titles that carry notes about the release, such as "(2011 Remaster)".
public enum TitleCleaner {
    private static let notes = [
        "remaster", "remastered", "deluxe", "bonus track", "official video", "official audio", "official music video",
        "official lyric video", "lyric video", "lyrics", "visualizer", "visualiser", "explicit", "album version",
        "single version", "radio edit", "mono", "stereo", "hd", "4k", "hq", "anniversary edition", "expanded edition",
    ]
    /// Notes that name a different performance stay, because they tell songs apart.
    private static let kept = ["live", "remix", "acoustic", "demo", "cover", "instrumental", "feat", "ft.", "with "]

    public static func clean(_ title: String) -> String {
        var result = title
        // Bracketed notes at the end: "Song (2011 Remaster) [Official Video]".
        while let range = result.range(of: #"\s*[\(\[][^\(\)\[\]]*[\)\]]\s*$"#, options: .regularExpression),
              isNote(String(result[range])) {
            result.removeSubrange(range)
        }
        // A note after a dash: "Song - 2011 Remaster".
        if let dash = result.range(of: " - ", options: .backwards), isNote(String(result[dash.upperBound...])) {
            result.removeSubrange(dash.lowerBound...)
        }
        let trimmed = result.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? title : trimmed
    }

    private static func isNote(_ text: String) -> Bool {
        let words = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " ()[]"))
        guard !kept.contains(where: words.contains) else { return false }
        return notes.contains { note in
            words.range(of: #"(^|[^a-z])"# + NSRegularExpression.escapedPattern(for: note) + #"($|[^a-z])"#, options: .regularExpression) != nil
        }
    }
}
