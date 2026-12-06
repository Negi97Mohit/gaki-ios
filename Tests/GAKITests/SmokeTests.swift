import XCTest
@testable import GAKI

final class SmokeTests: XCTestCase {
    func testBundleIdentifier() {
        XCTAssertEqual(Bundle.main.bundleIdentifier != nil, true)
    }
}
