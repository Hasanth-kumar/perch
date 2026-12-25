import CoreGraphics
import Testing
@testable import NotchGeometry

/// Values reported by a MacBook Air M2 at its default resolution.
private let macBookAir = ScreenMetrics(
    frame: CGRect(x: 0, y: 0, width: 1470, height: 956),
    safeAreaTop: 32,
    leftArea: CGRect(x: 0, y: 924, width: 645.5, height: 32),
    rightArea: CGRect(x: 824.5, y: 924, width: 645.5, height: 32),
    menuBarHeight: 33
)

private func external(menuBar: CGFloat = 24, origin: CGPoint = .zero, width: CGFloat = 2560) -> ScreenMetrics {
    ScreenMetrics(
        frame: CGRect(origin: origin, size: CGSize(width: width, height: 1440)),
        safeAreaTop: 0, leftArea: nil, rightArea: nil, menuBarHeight: menuBar
    )
}

@Suite struct HousingTests {
    @Test func matchesPhysicalNotch() {
        let housing = Housing.resolve(macBookAir)
        #expect(housing.kind == .physicalNotch)
        #expect(housing.rect == CGRect(x: 645.5, y: 924, width: 179, height: 32))
    }

    @Test func simulatesNotchOnScreensWithoutOne() {
        let housing = Housing.resolve(external())
        #expect(housing.kind == .simulatedNotch)
        #expect(housing.rect.midX == 1280)
        #expect(housing.rect.maxY == 1440)
    }

    @Test func followsScreensAtNegativeOrigins() {
        let screen = external(origin: CGPoint(x: -2560, y: -300))
        let housing = Housing.resolve(screen)
        #expect(housing.rect.midX == -1280)
        #expect(housing.rect.maxY == 1140)
        #expect(screen.frame.contains(housing.rect))
    }

    @Test func survivesHiddenMenuBar() {
        #expect(Housing.resolve(external(menuBar: 0)).rect.height == 24)
    }

    @Test func pillFloatsBelowTheTopEdge() {
        let screen = external()
        let housing = Housing.resolve(screen, notchlessStyle: .pill)
        #expect(housing.kind == .pill)
        #expect(housing.rect.maxY < screen.frame.maxY)
    }

    @Test func pillStyleNeverReplacesARealNotch() {
        #expect(Housing.resolve(macBookAir, notchlessStyle: .pill).kind == .physicalNotch)
    }

    @Test func adjustmentIsClampedAndStaysCentred() {
        let housing = Housing.resolve(macBookAir, adjustment: NotchAdjustment(width: 500, height: -3))
        #expect(housing.rect.width == 199)
        #expect(housing.rect.height == 29)
        #expect(housing.rect.midX == 735)
        #expect(housing.rect.maxY == 956)
    }
}

@Suite struct LayoutTests {
    private let states: [IslandExtent] = [
        .idle,
        IslandExtent(wing: 36, drop: 7, corner: 15, flare: 6),
        IslandExtent(wing: 95.5, drop: 0, corner: 12, flare: 6),
        IslandExtent(wing: 100, drop: 112, corner: 28, flare: 10),
    ]

    @Test func idlePanelCoversTheNotchAndNothingElse() {
        let layout = IslandLayout(housing: .resolve(macBookAir))
        #expect(layout.panelFrame(for: layout.shape(for: .idle)) == CGRect(x: 645, y: 924, width: 180, height: 32))
    }

    @Test(arguments: [macBookAir, external(), external(width: 1511), external(origin: CGPoint(x: -1511, y: 7))])
    func panelStaysCentredOnWholePoints(screen: ScreenMetrics) {
        for style in NotchlessStyle.allCases {
            let layout = IslandLayout(housing: .resolve(screen, notchlessStyle: style))
            for state in states {
                let frame = layout.panelFrame(for: layout.shape(for: state))
                #expect(frame == frame.integral)
                #expect(frame.midX == layout.housing.rect.midX)
                #expect(frame.contains(layout.bodyFrame(for: layout.shape(for: state))))
            }
        }
    }

    @Test func outlineStaysInsideThePanel() {
        for style in NotchlessStyle.allCases {
            for screen in [macBookAir, external()] {
                let layout = IslandLayout(housing: .resolve(screen, notchlessStyle: style))
                for state in states {
                    let spec = layout.shape(for: state)
                    let panel = layout.panelFrame(for: spec)
                    let box = IslandOutline.path(spec, midX: panel.width / 2).boundingBoxOfPath
                    #expect(box.minX >= 0 && box.maxX <= panel.width)
                    #expect(box.minY >= 0 && box.maxY <= panel.height)
                }
            }
        }
    }

    @Test func outlineRoundsBottomCornersAndFlaresAtTheTop() {
        let spec = IslandShapeSpec(size: CGSize(width: 200, height: 100), flare: 10, topRadius: 0, bottomRadius: 20)
        let path = IslandOutline.path(spec, midX: 110)
        #expect(path.contains(CGPoint(x: 110, y: 50)))
        #expect(!path.contains(CGPoint(x: 11, y: 99)))
        #expect(path.contains(CGPoint(x: 8, y: 0.5)))
        #expect(!path.contains(CGPoint(x: 8, y: 9)))
    }

    @Test func outlineSurvivesDegenerateSizes() {
        for size in [CGSize.zero, CGSize(width: 1, height: 1), CGSize(width: -5, height: 10)] {
            let spec = IslandShapeSpec(size: size, flare: 10, topRadius: 0, bottomRadius: 20)
            #expect(!IslandOutline.path(spec, midX: 50).boundingBoxOfPath.width.isNaN)
        }
    }

    @Test func lowerEdgeRunsLeftToRightInsideTheOutline() {
        for extent in states {
            let layout = IslandLayout(housing: .resolve(macBookAir))
            let spec = layout.shape(for: extent)
            let outline = IslandOutline.path(spec, midX: 300)
            let line = IslandOutline.lowerEdge(spec, midX: 300, inset: 3.5)
            #expect(line.currentPoint.x > 300)
            #expect(outline.contains(line.currentPoint))
            #expect(abs(line.boundingBoxOfPath.midX - 300) < 0.001)
            #expect(line.boundingBoxOfPath.maxY == spec.size.height - 3.5)
        }
    }

    @Test func meterLineClearsTheCamera() {
        // The line is only useful if it is below the housing, where there are pixels.
        let layout = IslandLayout(housing: .resolve(macBookAir))
        let spec = layout.shape(for: IslandExtent(wing: 36, drop: 7, corner: 15, flare: 6))
        let line = IslandOutline.lowerEdge(spec, midX: 0, inset: 3.5)
        #expect(line.boundingBoxOfPath.maxY - 1 > layout.housing.rect.height)
    }

    @Test func interpolationReachesBothEnds() {
        let layout = IslandLayout(housing: .resolve(macBookAir))
        let a = layout.shape(for: states[1]), b = layout.shape(for: states[3])
        #expect(a.interpolated(to: b, by: 0) == a)
        #expect(a.interpolated(to: b, by: 1) == b)
        let middle = a.interpolated(to: b, by: 0.5)
        #expect(middle.size.height > a.size.height && middle.size.height < b.size.height)
    }

    @Test func scrubbingFollowsThePointerAlongTheCurve() {
        let spec = IslandLayout(housing: .resolve(macBookAir)).shape(for: states[3])
        func fraction(_ x: CGFloat) -> CGFloat { IslandOutline.lowerEdgeFraction(at: x, spec, inset: 5) }
        #expect(fraction(-50) == 0 && fraction(5) == 0)
        #expect(abs(fraction(spec.size.width - 5) - 1) < 0.0001 && abs(fraction(9999) - 1) < 0.0001)
        #expect(abs(fraction(spec.size.width / 2) - 0.5) < 0.0001)
        let steps = stride(from: 0, through: spec.size.width, by: 1).map(fraction)
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 })

        // Compare with the distance actually travelled along the drawn line.
        let x: CGFloat = 5 + 23 * 0.6, radius: CGFloat = 23
        let drawn = IslandOutline.lowerEdge(spec, midX: spec.size.width / 2, inset: 5).copy(dashingWithPhase: 0, lengths: [1, 0.0001])
        var travelled: CGFloat = 0, total: CGFloat = 0, last: CGPoint?
        drawn.applyWithBlock { element in
            guard element.pointee.type != .closeSubpath else { return }
            let count = element.pointee.type == .addCurveToPoint ? 3 : element.pointee.type == .addQuadCurveToPoint ? 2 : 1
            let point = element.pointee.points[count - 1]
            if let last {
                let step = hypot(point.x - last.x, point.y - last.y)
                total += step
                if point.x <= x { travelled += step }
            }
            last = point
        }
        #expect(radius == spec.bottomRadius - 5)
        #expect(abs(fraction(x) - travelled / total) < 0.005)
    }

    @Test func emptyShapeDoesNotBreakScrubbing() {
        let empty = IslandShapeSpec(size: .zero, flare: 0, topRadius: 0, bottomRadius: 0)
        #expect(IslandOutline.lowerEdgeFraction(at: 10, empty, inset: 5) == 0)
    }
}
