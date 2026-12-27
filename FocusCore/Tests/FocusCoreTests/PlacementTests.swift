import Foundation
import Testing
@testable import FocusCore

/// The screen area is 1000 × 800 and starts at (100, 50), with y going up as on the Mac.
@Suite struct PlacementTests {
    private let area = CGRect(x: 100, y: 50, width: 1000, height: 800)
    private let slim = CGSize(width: 60, height: 400), open = CGSize(width: 320, height: 300)

    @Test(arguments: [(WidgetHeight.top, 438.0), (.middle, 250), (.bottom, 62)])
    func theWidgetSitsAtTheChosenHeight(height: WidgetHeight, y: Double) {
        #expect(height.frame(for: slim, in: area) == CGRect(x: 1028, y: y, width: 60, height: 400))
    }

    @Test(arguments: WidgetHeight.allCases)
    func theRightEdgeStaysStillWhenItOpens(height: WidgetHeight) {
        #expect(height.frame(for: slim, in: area).maxX == 1088)
        #expect(height.frame(for: open, in: area).maxX == 1088)
    }

    @Test func theTopAndBottomEdgesStayStillWhenItOpensThere() {
        #expect(WidgetHeight.top.frame(for: slim, in: area).maxY == WidgetHeight.top.frame(for: open, in: area).maxY)
        #expect(WidgetHeight.bottom.frame(for: slim, in: area).minY == WidgetHeight.bottom.frame(for: open, in: area).minY)
    }

    @Test func anUnknownSavedHeightIsNotAccepted() {
        #expect(WidgetHeight(rawValue: "middle") == .middle)
        #expect(WidgetHeight(rawValue: "sideways") == nil)
    }
}
