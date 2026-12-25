import CoreGraphics

/// Size and corners of the island in one state. Every value can be animated.
public struct IslandShapeSpec: Equatable, Sendable {
    public var size: CGSize
    /// Outward curve where the island meets the top of the screen. It is drawn outside `size`.
    public var flare: CGFloat
    /// Ordinary rounding of the top corners, used by the pill.
    public var topRadius: CGFloat
    public var bottomRadius: CGFloat

    public init(size: CGSize, flare: CGFloat, topRadius: CGFloat, bottomRadius: CGFloat) {
        self.size = size
        self.flare = flare
        self.topRadius = topRadius
        self.bottomRadius = bottomRadius
    }

    /// Part of the way to another shape. A fraction of 0 is this one, 1 is the other.
    public func interpolated(to other: IslandShapeSpec, by fraction: CGFloat) -> IslandShapeSpec {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * fraction }
        return IslandShapeSpec(
            size: CGSize(width: mix(size.width, other.size.width), height: mix(size.height, other.size.height)),
            flare: mix(flare, other.flare),
            topRadius: mix(topRadius, other.topRadius),
            bottomRadius: mix(bottomRadius, other.bottomRadius)
        )
    }
}

/// How far the island reaches past its housing in one state.
public struct IslandExtent: Equatable, Sendable {
    /// Width added on each side.
    public var wing: CGFloat
    /// Height added below.
    public var drop: CGFloat
    public var corner: CGFloat
    public var flare: CGFloat

    public init(wing: CGFloat, drop: CGFloat, corner: CGFloat, flare: CGFloat) {
        self.wing = wing
        self.drop = drop
        self.corner = corner
        self.flare = flare
    }

    /// Rounder than the real notch, so black never shows past its corners.
    public static let idle = IslandExtent(wing: 0, drop: 0, corner: 12, flare: 0)
}

public struct IslandLayout: Equatable, Sendable {
    public let housing: Housing

    public init(housing: Housing) {
        self.housing = housing
    }

    public func shape(for extent: IslandExtent) -> IslandShapeSpec {
        let size = CGSize(
            width: housing.rect.width + extent.wing * 2,
            height: housing.rect.height + extent.drop
        )
        guard housing.kind == .pill else {
            return IslandShapeSpec(
                size: size, flare: extent.flare, topRadius: 0, bottomRadius: min(extent.corner, size.height / 2)
            )
        }
        let corner = extent.drop == 0 ? size.height / 2 : min(max(extent.corner, 14), size.height / 2)
        return IslandShapeSpec(size: size, flare: 0, topRadius: corner, bottomRadius: corner)
    }

    /// Where the island's body sits on screen. It always hangs from the housing's top centre.
    public func bodyFrame(for spec: IslandShapeSpec) -> CGRect {
        CGRect(
            x: housing.rect.midX - spec.size.width / 2,
            y: housing.rect.maxY - spec.size.height,
            width: spec.size.width,
            height: spec.size.height
        )
    }

    /// The window frame for a shape. Windows sit on whole points, so this grows outwards.
    /// It stays centred because a housing's middle is always on a whole or half point.
    public func panelFrame(for spec: IslandShapeSpec) -> CGRect {
        bodyFrame(for: spec).insetBy(dx: -spec.flare, dy: 0).integral
    }
}

public enum IslandOutline {
    /// The outline with y pointing down, its body centred on `midX` and hanging from y = 0.
    public static func path(_ spec: IslandShapeSpec, midX: CGFloat) -> CGPath {
        let w = max(spec.size.width, 0), h = max(spec.size.height, 0)
        let limit = min(w, h) / 2
        let bottom = min(max(spec.bottomRadius, 0), limit)
        let top = min(max(spec.topRadius, 0), limit)
        let flare = min(max(spec.flare, 0), h - bottom)
        let l = midX - w / 2, r = midX + w / 2
        let path = CGMutablePath()

        if top > 0 {
            path.move(to: CGPoint(x: l + top, y: 0))
            path.addLine(to: CGPoint(x: r - top, y: 0))
            path.addArc(tangent1End: CGPoint(x: r, y: 0), tangent2End: CGPoint(x: r, y: top), radius: top)
        } else {
            path.move(to: CGPoint(x: l - flare, y: 0))
            path.addLine(to: CGPoint(x: r + flare, y: 0))
            path.addQuadCurve(to: CGPoint(x: r, y: flare), control: CGPoint(x: r, y: 0))
        }
        path.addLine(to: CGPoint(x: r, y: h - bottom))
        path.addArc(tangent1End: CGPoint(x: r, y: h), tangent2End: CGPoint(x: r - bottom, y: h), radius: bottom)
        path.addLine(to: CGPoint(x: l + bottom, y: h))
        path.addArc(tangent1End: CGPoint(x: l, y: h), tangent2End: CGPoint(x: l, y: h - bottom), radius: bottom)
        if top > 0 {
            path.addLine(to: CGPoint(x: l, y: top))
            path.addArc(tangent1End: CGPoint(x: l, y: 0), tangent2End: CGPoint(x: l + top, y: 0), radius: top)
        } else {
            path.addLine(to: CGPoint(x: l, y: flare))
            path.addQuadCurve(to: CGPoint(x: l - flare, y: 0), control: CGPoint(x: l, y: 0))
        }
        path.closeSubpath()
        return path
    }

    /// How far along the lower contour a point at `x` lies, from 0 to 1.
    /// `x` is measured from the left of the body. The curved ends make this uneven.
    public static func lowerEdgeFraction(at x: CGFloat, _ spec: IslandShapeSpec, inset: CGFloat) -> CGFloat {
        let w = max(spec.size.width - inset * 2, 0), h = max(spec.size.height - inset, 0)
        let radius = min(max(spec.bottomRadius - inset, 0), min(w / 2, h))
        let arc = radius * .pi / 2, straight = w - radius * 2, total = arc * 2 + straight
        guard total > 0 else { return 0 }
        let x = min(max(x - inset, 0), w)
        if x < radius { return radius * acos(1 - x / radius) / total }
        if x > w - radius { return 1 - radius * acos(1 - (w - x) / radius) / total }
        return (arc + x - radius) / total
    }

    /// The lower contour, from the left corner to the right, set `inset` inside the outline.
    /// It passes under the camera housing, so all of it is visible.
    public static func lowerEdge(_ spec: IslandShapeSpec, midX: CGFloat, inset: CGFloat) -> CGPath {
        let w = max(spec.size.width - inset * 2, 0), h = max(spec.size.height - inset, 0)
        let radius = min(max(spec.bottomRadius - inset, 0), min(w / 2, h))
        let l = midX - w / 2, r = midX + w / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: l, y: h - radius))
        path.addArc(tangent1End: CGPoint(x: l, y: h), tangent2End: CGPoint(x: l + radius, y: h), radius: radius)
        path.addLine(to: CGPoint(x: r - radius, y: h))
        path.addArc(tangent1End: CGPoint(x: r, y: h), tangent2End: CGPoint(x: r, y: h - radius), radius: radius)
        return path
    }
}
