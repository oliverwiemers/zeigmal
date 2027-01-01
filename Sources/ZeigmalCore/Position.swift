import Foundation

/// Where the lines sit: a corner or edge, and the distance from it. All rectangles have their origin at the top left.
public struct Position: Equatable, Sendable {
    public var anchor: Placement
    public var marginX: Double
    public var marginY: Double

    public init(anchor: Placement, marginX: Double, marginY: Double) {
        self.anchor = anchor
        self.marginX = marginX
        self.marginY = marginY
    }

    /// How close to the middle a dragged line has to be to become centred.
    static let snap = 30.0

    public func frame(of size: CGSize, in bounds: CGSize) -> CGRect {
        let x = switch anchor {
        case .topLeft, .bottomLeft: marginX
        case .topCenter, .bottomCenter: (bounds.width - size.width) / 2
        case .topRight, .bottomRight: bounds.width - marginX - size.width
        }
        return CGRect(
            origin: CGPoint(x: x, y: anchor.isTop ? marginY : bounds.height - marginY - size.height), size: size)
    }

    /// The position that puts a line at `frame`, measured from the nearest edges so that it grows towards the middle.
    public func moved(to frame: CGRect, in bounds: CGSize) -> Position {
        let x = min(max(0, frame.minX), max(0, bounds.width - frame.width))
        let y = min(max(0, frame.minY), max(0, bounds.height - frame.height))
        let fromRight = max(0, bounds.width - x - frame.width)
        let fromBottom = max(0, bounds.height - y - frame.height)
        let isTop = y < fromBottom
        var result = self
        result.marginY = isTop ? y : fromBottom
        if abs(x - fromRight) / 2 <= Self.snap {
            result.anchor = isTop ? .topCenter : .bottomCenter
        } else if x < fromRight {
            result.anchor = isTop ? .topLeft : .bottomLeft
            result.marginX = x
        } else {
            result.anchor = isTop ? .topRight : .bottomRight
            result.marginX = fromRight
        }
        return result
    }
}

extension Preferences {
    public var position: Position {
        get { Position(anchor: anchor, marginX: marginX, marginY: marginY) }
        set { (anchor, marginX, marginY) = (newValue.anchor, newValue.marginX, newValue.marginY) }
    }
}
