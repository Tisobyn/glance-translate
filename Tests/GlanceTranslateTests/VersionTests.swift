import XCTest
@testable import GlanceTranslate

final class VersionTests: XCTestCase {
    func testNumericOrder() {
        XCTAssertTrue(UpdateFeature.isNewer("1.10", than: "1.9"))
        XCTAssertTrue(UpdateFeature.isNewer("1.0.1", than: "1.0"))
        XCTAssertFalse(UpdateFeature.isNewer("1.0", than: "1"))
        XCTAssertFalse(UpdateFeature.isNewer("1.4.9", than: "1.5.0"))
    }

    func testLeadingV() {
        XCTAssertTrue(UpdateFeature.isNewer("v1.5.1", than: "1.5.0"))
    }
}
