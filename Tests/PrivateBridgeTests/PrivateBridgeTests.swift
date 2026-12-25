import Testing
@testable import PrivateBridge

@Suite struct SpaceReaderTests {
    private func display(_ id: String, type: Any) -> [String: Any] {
        ["Display Identifier": id, "Current Space": ["type": type]]
    }

    @Test func findsFullScreenDisplays() {
        let report = SpaceReader.parse([display("A", type: 0), display("B", type: 4)])
        #expect(report.displays == ["B"])
        #expect(!report.contains("A") && report.contains("B"))
    }

    @Test func sharedSpacesApplyToEveryDisplay() {
        #expect(SpaceReader.parse([display("Main", type: 4)]).contains("anything"))
    }

    @Test func toleratesUnexpectedData() {
        #expect(SpaceReader.parse([[:], ["Display Identifier": 5], display("A", type: "4")]).displays.isEmpty)
    }
}
