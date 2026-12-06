import XCTest
@testable import GAKI

@MainActor
final class ShellModelTests: XCTestCase {
    func testSelectChangesTabAndExpands() {
        let model = ShellModel()
        model.collapse()
        model.select(.studio)
        XCTAssertEqual(model.selected, .studio)
        XCTAssertFalse(model.isCompact)
    }

    func testCollapseAndExpand() {
        let model = ShellModel()
        model.collapse()
        XCTAssertTrue(model.isCompact)
        model.expand()
        XCTAssertFalse(model.isCompact)
    }

    func testFiveTabsWithGoLiveEmphasized() {
        XCTAssertEqual(AppTab.allCases.count, 5)
        XCTAssertEqual(AppTab.allCases.filter { $0.item.isEmphasized }, [.goLive])
    }
}
