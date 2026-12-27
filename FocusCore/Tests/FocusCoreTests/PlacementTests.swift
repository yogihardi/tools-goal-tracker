import Foundation
import Testing
@testable import FocusCore

/// The screen area is 1000 × 800 and starts at (100, 50), with y going up as on the Mac.
@Suite struct PlacementTests {
    private let area = CGRect(x: 100, y: 50, width: 1000, height: 800)
    private let open = CGSize(width: 320, height: 300)

    @Test(arguments: [
        (WidgetEdge.top, CGRect(x: 440, y: 778, width: 320, height: 60)),
        (.bottom, CGRect(x: 440, y: 62, width: 320, height: 60)),
        (.left, CGRect(x: 112, y: 250, width: 60, height: 400)),
        (.right, CGRect(x: 1028, y: 250, width: 60, height: 400)),
    ])
    func theSlimBarSitsInTheMiddleOfItsEdge(edge: WidgetEdge, frame: CGRect) {
        #expect(edge.frame(for: edge.slimSize, in: area) == frame)
    }

    @Test(arguments: WidgetEdge.allCases)
    func itStaysCentredAndItsEdgeStaysStillWhenItOpens(edge: WidgetEdge) {
        let slim = edge.frame(for: edge.slimSize, in: area), opened = edge.frame(for: open, in: area)
        #expect(opened.size == open)
        #expect(area.contains(opened))
        switch edge {
        case .top: #expect(slim.maxY == opened.maxY && slim.midX == opened.midX)
        case .bottom: #expect(slim.minY == opened.minY && slim.midX == opened.midX)
        case .left: #expect(slim.minX == opened.minX && slim.midY == opened.midY)
        case .right: #expect(slim.maxX == opened.maxX && slim.midY == opened.midY)
        }
    }

    @Test func anUnknownSavedEdgeIsNotAccepted() {
        #expect(WidgetEdge(rawValue: "left") == .left)
        #expect(WidgetEdge(rawValue: "middle") == nil)
    }
}
