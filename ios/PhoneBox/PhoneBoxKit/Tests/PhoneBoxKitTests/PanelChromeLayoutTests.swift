import XCTest
@testable import PhoneBoxKit

final class PanelChromeLayoutTests: XCTestCase {
    func testDynamicIslandPortraitReclaimsTopBar() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 59, trailingSafeArea: 0)

        XCTAssertEqual(layout.buttonPlacement, .topSafeArea)
        XCTAssertEqual(layout.panelTopInset, 0)
        XCTAssertEqual(layout.buttonTopPadding, 7.5)
        XCTAssertEqual(layout.buttonTrailingPadding, 14)
        XCTAssertLessThanOrEqual(layout.buttonTopPadding + PanelChromeLayout.buttonSize, 59)
    }

    func testLargerDynamicIslandPortraitStaysAlignedAndClearOfPanel() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 62, trailingSafeArea: 0)

        XCTAssertEqual(layout.buttonPlacement, .topSafeArea)
        XCTAssertEqual(layout.panelTopInset, 0)
        XCTAssertEqual(layout.buttonTopPadding, 9)
        XCTAssertEqual(layout.buttonTrailingPadding, 14)
        XCTAssertLessThanOrEqual(layout.buttonTopPadding + PanelChromeLayout.buttonSize, 62)
    }

    func testNotchedPortraitModelsKeepButtonInsideTopSafeArea() {
        for top in [44.0, 47.0, 50.0] {
            let layout = PanelChromeLayout.resolve(topSafeArea: top, trailingSafeArea: 0)

            XCTAssertEqual(layout.buttonPlacement, .topSafeArea)
            XCTAssertEqual(layout.panelTopInset, 0)
            XCTAssertGreaterThanOrEqual(layout.buttonTopPadding, 0)
            XCTAssertLessThanOrEqual(layout.buttonTopPadding + PanelChromeLayout.buttonSize, top)
            XCTAssertEqual(layout.buttonTrailingPadding, PanelChromeLayout.topSafeAreaButtonTrailing)
        }
    }

    func testPortraitRespectsTrailingSafeAreaWhenLargerThanDefaultMargin() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 59, trailingSafeArea: 28)

        XCTAssertEqual(layout.buttonPlacement, .topSafeArea)
        XCTAssertEqual(layout.buttonTrailingPadding, 28)
    }

    func testLandscapeFaceIdPlacesButtonInTrailingSafeAreaClearOfCorner() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 0, trailingSafeArea: 59)

        XCTAssertEqual(layout.buttonPlacement, .trailingSafeArea)
        XCTAssertEqual(layout.panelTopInset, 0)
        XCTAssertEqual(layout.buttonTopPadding, 24)
        XCTAssertEqual(layout.buttonTrailingPadding, 15)
        XCTAssertLessThanOrEqual(layout.buttonTrailingPadding + PanelChromeLayout.buttonSize, 59)
    }

    func testLandscapeLargerDynamicIslandStaysClearOfCornerAndIsland() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 0, trailingSafeArea: 62)

        XCTAssertEqual(layout.buttonPlacement, .trailingSafeArea)
        XCTAssertEqual(layout.panelTopInset, 0)
        XCTAssertEqual(layout.buttonTopPadding, 24)
        XCTAssertEqual(layout.buttonTrailingPadding, 18)
        // Top-right corner of the 44×44 touch target stays strictly inside an R = 62 pt display corner arc.
        let dx = 62.0 - layout.buttonTrailingPadding
        let dy = layout.buttonTopPadding - 62.0
        XCTAssertLessThan((dx * dx + dy * dy).squareRoot(), 62.0)
    }

    func testLandscapeNotchBoundaryAt44PointsDoesNotOverlapPanel() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 0, trailingSafeArea: 44)

        XCTAssertEqual(layout.buttonPlacement, .trailingSafeArea)
        XCTAssertEqual(layout.panelTopInset, 0)
        XCTAssertEqual(layout.buttonTopPadding, 24)
        XCTAssertEqual(layout.buttonTrailingPadding, 0)
    }

    func testLandscapeRespectsNonZeroTopSafeAreaWhenLargerThanCornerOffset() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 32, trailingSafeArea: 59)

        XCTAssertEqual(layout.buttonPlacement, .trailingSafeArea)
        XCTAssertEqual(layout.buttonTopPadding, 32)
        XCTAssertEqual(layout.buttonTrailingPadding, 15)
    }

    func testHomeButtonIPhoneFallsBackToTopBar() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 0, trailingSafeArea: 0)

        XCTAssertEqual(layout.buttonPlacement, .topBar)
        XCTAssertEqual(layout.panelTopInset, 44)
        XCTAssertEqual(layout.buttonTopPadding, 0)
        XCTAssertEqual(layout.buttonTrailingPadding, 4)
    }

    func testIPadFallsBackToTopBarAbovePanel() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 24, trailingSafeArea: 0)

        XCTAssertEqual(layout.buttonPlacement, .topBar)
        XCTAssertEqual(layout.panelTopInset, 44)
        XCTAssertEqual(layout.buttonTopPadding, 24)
        XCTAssertEqual(layout.buttonTrailingPadding, 4)
        // Button sits strictly above the panel (24 + 44 == topSafeArea + panelTopInset).
        XCTAssertEqual(layout.buttonTopPadding + PanelChromeLayout.buttonSize, 24 + layout.panelTopInset)
    }

    func testJustBelowThresholdFallsBackToTopBar() {
        let layout = PanelChromeLayout.resolve(topSafeArea: 43.9, trailingSafeArea: 43.9)

        XCTAssertEqual(layout.buttonPlacement, .topBar)
        XCTAssertEqual(layout.panelTopInset, 44)
        XCTAssertEqual(layout.buttonTopPadding, 43.9, accuracy: 0.001)
        XCTAssertEqual(layout.buttonTrailingPadding, 47.9, accuracy: 0.001)
    }

    func testNegativeAndNonFiniteSafeAreasAreSanitized() {
        let cases: [(Double, Double)] = [
            (-12, -5),
            (.nan, .infinity),
            (-.infinity, .nan),
        ]
        for (top, trailing) in cases {
            let layout = PanelChromeLayout.resolve(topSafeArea: top, trailingSafeArea: trailing)
            XCTAssertEqual(layout.buttonPlacement, .topBar)
            XCTAssertEqual(layout.panelTopInset, 44)
            XCTAssertEqual(layout.buttonTopPadding, 0)
            XCTAssertEqual(layout.buttonTrailingPadding, 4)
        }
    }
}
